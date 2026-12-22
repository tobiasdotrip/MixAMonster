--!strict
--[[
	PortraitReveal.luau
	Module partage MixAMonster V3 (Planche.png cadres 2 & 4) :
	- Portraits 3D ViewportFrame recadres sur GetBoundingBox() (transparentBg, uniformGridScale, silhouette 3D nette)
	- Portraits 3D d'oeufs (avec support transparentBg)
	- Badges V3 (ivoire/teinte douce + bord #19344A + pastille + symbole + nom FR)
	- Ecrans de revelation plein écran (02 Eclosion & 04 Hybride/Mutation)
	Nettoyage strict des connexions RunService et des effets pour zero fuite memoire.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local RevealFX = require(script.Parent:WaitForChild("RevealFX"))
local PetMotion = require(script.Parent:WaitForChild("PetMotion"))

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local dressCompanion = require(script.Parent:WaitForChild("Companions"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))

local ClientFolder = script.Parent
local UIThemeV3 = require(ClientFolder:WaitForChild("UIThemeV3"))

local PortraitReveal = {}

local C = UIThemeV3.COLORS

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local SILHOUETTE_PART_COLOR = hex("#1B2B3B")
local ELECTRIC_CYAN = hex("#2CC9F0")

type BadgeStyle = {
	nameFr: string,
	symbol: string,
	bg: Color3,
	dot: Color3,
	border: Color3,
	text: Color3,
}

local MUTATION_STYLES: { [string]: BadgeStyle } = {
	Golden = {
		nameFr = "Doré",
		symbol = "★",
		bg = hex("#FFF6D1"),
		dot = hex("#FFB51E"),
		border = C.INK,
		text = C.INK,
	},
	Frozen = {
		nameFr = "Givré",
		symbol = "❄",
		bg = hex("#E2F6FF"),
		dot = hex("#39A5EE"),
		border = C.INK,
		text = C.INK,
	},
	Electric = {
		nameFr = "Électrique",
		symbol = "⚡",
		bg = hex("#FFF8CC"),
		dot = hex("#2CC9F0"),
		border = C.INK,
		text = C.INK,
	},
	Galaxy = {
		nameFr = "Galaxie",
		symbol = GameConfig.MUTATIONS.Galaxy.icon,
		bg = hex("#EFE3FF"),
		dot = hex("#8B4EF6"),
		border = C.INK,
		text = hex("#341866"),
	},
	Void = {
		nameFr = "Néant",
		symbol = "◉",
		bg = hex("#2B1944"),
		dot = hex("#D59BFF"),
		border = hex("#9E62E6"),
		text = C.IVORY,
	},
}

local SIZE_STYLES: { [string]: BadgeStyle } = {
	Tiny = {
		nameFr = "Minuscule",
		symbol = "▼",
		bg = hex("#E2FBE9"),
		dot = C.GREEN_OK,
		border = C.INK,
		text = C.INK,
	},
	Titanic = {
		nameFr = "Titanesque",
		symbol = "▲",
		bg = hex("#FFEDD5"),
		dot = hex("#F59E0B"),
		border = C.INK,
		text = C.INK,
	},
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

local function stripWorldOnlyChildren(model: Model)
	for _, desc in ipairs(model:GetDescendants()) do
		if
			desc.Name == "CreatureBillboard"
			or desc.Name == "ArcChargedBadge"
			or desc.Name == "Hitbox"
			or desc:IsA("BillboardGui")
			or desc:IsA("ClickDetector")
			or desc:IsA("Highlight")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Beam")
		then
			desc:Destroy()
		end
	end
end

-- Garantit que les yeux (PreserveFace = true) restent toujours lisibles meme sous 5 mutations
local function ensureFaceReadable(model: Model)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc:GetAttribute("PreserveFace") == true then
			desc.Transparency = 0
			if string.sub(desc.Name, 1, 12) == "EyeHighlight" then
				desc.Color = Color3.new(1, 1, 1)
				desc.Material = Enum.Material.Neon
			end
		end
	end
end

local function applySilhouetteToModel(model: Model)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			if string.sub(desc.Name, 1, 12) == "EyeHighlight" then
				desc.Transparency = 1
			elseif desc.Name ~= "RootPart" and desc.Transparency < 0.98 then
				desc.Color = SILHOUETTE_PART_COLOR
				desc.Material = Enum.Material.SmoothPlastic
				desc.Reflectance = 0
				desc.Transparency = 0
			end
		end
	end
end

local function computeCameraCFrame(center: Vector3, distance: number, yawRad: number, pitchRad: number): CFrame
	local cosP = math.cos(pitchRad)
	local dir = Vector3.new(
		math.sin(yawRad) * cosP,
		math.sin(pitchRad),
		-math.cos(yawRad) * cosP
	)
	return CFrame.lookAt(center + dir * distance, center)
end

----------------------------------------------------------------------
-- 1. Portrait 3D d'une creature (normal ou silhouette 3D)
----------------------------------------------------------------------

export type CreaturePortraitOpts = {
	speciesId: string,
	mutations: { string }?,
	size: string?,
	silhouette: boolean?,
	bgColor: Color3?,
	transparentBg: boolean?,
	uniformGridScale: boolean?,
	cornerRadius: number?,
	sizeUdim: UDim2?,
	position: UDim2?,
	zIndex: number?,
	yawDeg: number?,
	spin: boolean?,
}

function PortraitReveal.createCreaturePortrait(parent: Instance, opts: CreaturePortraitOpts): ViewportFrame
	local speciesId = tostring(opts.speciesId or "brindille")
	local sizeId = tostring(opts.size or "Normal")
	local isSilhouette = opts.silhouette == true
	local isTransparentBg = opts.transparentBg == true
	local mutations = if isSilhouette then {} else Genetics.sortMutations(opts.mutations)

	local primaryMut = if isSilhouette then nil else CreatureVisuals.getDominantMutation(mutations)

	local vp = Instance.new("ViewportFrame")
	vp.Name = "CreaturePortrait_" .. speciesId
	vp.Size = opts.sizeUdim or UDim2.fromScale(1, 1)
	vp.Position = opts.position or UDim2.fromScale(0, 0)
	vp.BorderSizePixel = 0
	vp.ClipsDescendants = true
	vp.ZIndex = opts.zIndex or 1
	vp.LightDirection = Vector3.new(-0.75, -1.0, 0.9)

	if isTransparentBg then
		vp.BackgroundTransparency = 1
	else
		local baseBg = opts.bgColor or C.IVORY_SOFT
		local finalBg = baseBg
		if primaryMut and MUTATION_STYLES[primaryMut] then
			finalBg = baseBg:Lerp(MUTATION_STYLES[primaryMut].dot, 0.14)
		end
		vp.BackgroundColor3 = finalBg
		vp.BackgroundTransparency = 0

		local radius = if opts.cornerRadius ~= nil then opts.cornerRadius else 10
		if radius > 0 then
			UIThemeV3.addCorner(vp, radius)
		end

		if primaryMut and MUTATION_STYLES[primaryMut] then
			local mStyle = MUTATION_STYLES[primaryMut]
			UIThemeV3.addBorderStroke(vp, mStyle.dot, 2, 0.2)
			local grad = Instance.new("UIGradient")
			grad.Rotation = 90
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, mStyle.bg:Lerp(Color3.new(1, 1, 1), 0.35)),
			})
			grad.Parent = vp
		end
	end

	if isSilhouette then
		vp.Ambient = Color3.fromRGB(36, 52, 68)
		vp.LightColor = Color3.fromRGB(54, 72, 92)
	else
		vp.Ambient = Color3.fromRGB(205, 210, 222)
		vp.LightColor = Color3.fromRGB(255, 252, 244)
	end

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "PortraitWorld"
	worldModel.Parent = vp

	local model = CreatureVisuals.createCreatureModel({
		speciesId = speciesId,
		mutations = mutations,
		size = sizeId,
		reducedMotion = true,
	})
	local mesh = dressCompanion(model)
	stripWorldOnlyChildren(model)

	if isSilhouette then
		if mesh then mesh.TextureContent = Content.none end
		applySilhouetteToModel(model)
	elseif not mesh then
		ensureFaceReadable(model)
	end
	model.Parent = worldModel

	-- Cadrage precis a partir du volume reel GetBoundingBox() avec marge d'air autour des oreilles/cornes/feuilles/flammes
	local bbCf, bbSize = model:GetBoundingBox()
	if mesh then bbCf, bbSize = mesh.CFrame, mesh.Size end
	local center = bbCf.Position

	local fovDeg = 32
	local tanHalf = math.tan(math.rad(fovDeg * 0.5))
	local vertSpan = bbSize.Y * 1.12
	local horizSpan = math.max(bbSize.X, bbSize.Z * (if mesh then 0.75 else 1)) * 1.14
	local effectiveSpan = math.max(vertSpan, horizSpan)
	if mesh and (table.find(mutations, "Golden") or speciesId == "pinflamme") then
		center += Vector3.new(0,bbSize.Y*0.06,0)
		effectiveSpan *= 1.12
	end

	local fillRatio = 0.81
	if opts.uniformGridScale == true then
		fillRatio = 0.82
	elseif sizeId == "Tiny" then
		fillRatio = 0.63
	elseif sizeId == "Titanic" then
		fillRatio = if mesh then 0.89 else 0.94
	end
	local distance = math.max(2.2, (effectiveSpan * 0.5) / (tanHalf * fillRatio))

	local yawBase = math.rad(opts.yawDeg or (if mesh then -12 else -24))
	local pitchRad = math.rad(10)

	local cam = Instance.new("Camera")
	cam.Name = "PortraitCamera"
	cam.FieldOfView = fovDeg
	cam.CFrame = computeCameraCFrame(center, distance, yawBase, pitchRad)
	cam.Parent = vp
	vp.CurrentCamera = cam

	vp.Parent = parent

	if opts.spin == true then
		local bones = if mesh then PetMotion.bind(mesh) else nil
		local t0 = os.clock()
		local renderConn: RBXScriptConnection? = nil
		local ancConn: RBXScriptConnection? = nil
		local destConn: RBXScriptConnection? = nil

		local function cleanupSpin()
			if renderConn then
				renderConn:Disconnect()
				renderConn = nil
			end
			if ancConn then
				ancConn:Disconnect()
				ancConn = nil
			end
			if destConn then
				destConn:Disconnect()
				destConn = nil
			end
		end

		renderConn = RunService.RenderStepped:Connect(function()
			if not vp.Parent then
				cleanupSpin()
				return
			end
			if not vp.Visible then
				return
			end
			local elapsed = os.clock() - t0
			if bones then
				PetMotion.pose(bones, speciesId, elapsed, 0, bbSize.Y, 0, math.max(0, 1 - elapsed * 2))
			end
			local yawNow = yawBase + math.sin(elapsed * 0.9) * math.rad(12)
			cam.CFrame = computeCameraCFrame(center, distance, yawNow, pitchRad)
		end)
		ancConn = vp.AncestryChanged:Connect(function(_, newParent)
			if newParent == nil then
				cleanupSpin()
			end
		end)
		destConn = vp.Destroying:Connect(cleanupSpin)
	end

	return vp
end

----------------------------------------------------------------------
-- 2. Portrait 3D d'un oeuf (avec support transparentBg)
----------------------------------------------------------------------

export type EggPortraitOpts = {
	eggId: string,
	arcCharged: boolean?,
	bgColor: Color3?,
	transparentBg: boolean?,
	cornerRadius: number?,
	sizeUdim: UDim2?,
	position: UDim2?,
	zIndex: number?,
	yawDeg: number?,
}

function PortraitReveal.createEggPortrait(parent: Instance, opts: EggPortraitOpts): ViewportFrame
	local eggId = tostring(opts.eggId or "egg_meadow")
	local arcCharged = opts.arcCharged == true
	local isTransparentBg = opts.transparentBg == true

	local vp = Instance.new("ViewportFrame")
	vp.Name = "EggPortrait_" .. eggId
	vp.Size = opts.sizeUdim or UDim2.fromScale(1, 1)
	vp.Position = opts.position or UDim2.fromScale(0, 0)
	vp.BorderSizePixel = 0
	vp.ClipsDescendants = true
	vp.ZIndex = opts.zIndex or 1
	vp.Ambient = Color3.fromRGB(205, 210, 222)
	vp.LightColor = Color3.fromRGB(255, 252, 244)
	vp.LightDirection = Vector3.new(-0.75, -1.0, 0.9)

	if isTransparentBg then
		vp.BackgroundTransparency = 1
	else
		local baseBg = opts.bgColor or C.IVORY_SOFT
		vp.BackgroundColor3 = if arcCharged then baseBg:Lerp(ELECTRIC_CYAN, 0.14) else baseBg
		vp.BackgroundTransparency = 0

		local radius = if opts.cornerRadius ~= nil then opts.cornerRadius else 10
		if radius > 0 then
			UIThemeV3.addCorner(vp, radius)
		end
		if arcCharged then
			UIThemeV3.addBorderStroke(vp, ELECTRIC_CYAN, 2, 0.18)
		end
	end

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "EggWorld"
	worldModel.Parent = vp

	local model = CreatureVisuals.createEggModel(eggId, arcCharged)
	local eggMesh = dressCompanion(model)
	stripWorldOnlyChildren(model)
	model.Parent = worldModel

	local bbCf, bbSize = model:GetBoundingBox()
	if eggMesh then bbCf, bbSize = eggMesh.CFrame, eggMesh.Size end
	local center = bbCf.Position
	local fovDeg = 32
	local tanHalf = math.tan(math.rad(fovDeg * 0.5))
	local effectiveSpan = math.max(bbSize.Y * 1.10, math.max(bbSize.X, bbSize.Z) * 1.14)
	local distance = math.max(2.0, (effectiveSpan * 0.5) / (tanHalf * 0.83))

	local cam = Instance.new("Camera")
	cam.Name = "EggCamera"
	cam.FieldOfView = fovDeg
	cam.CFrame = computeCameraCFrame(center, distance, math.rad(opts.yawDeg or -22), math.rad(12))
	cam.Parent = vp
	vp.CurrentCamera = cam

	vp.Parent = parent
	return vp
end

----------------------------------------------------------------------
-- 3. Rangee de badges V3 (pastille couleur + symbole + nom FR)
----------------------------------------------------------------------

local function createBadgePill(parent: Instance, style: BadgeStyle, compact: boolean, zIndex: number, layoutOrder: number): Frame
	local pillH = if compact then 22 else 28
	local dotSize = if compact then 7 else 9
	local padX = if compact then 7 else 10
	local gap = if compact then 4 else 6
	local textSize = if compact then 12 else 14

	local pill = Instance.new("Frame")
	pill.Name = "Badge_" .. style.nameFr
	pill.Size = UDim2.new(0, 0, 0, pillH)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = style.bg
	pill.BorderSizePixel = 0
	pill.LayoutOrder = layoutOrder
	pill.ZIndex = zIndex
	pill.Parent = parent
	UIThemeV3.addCorner(pill, math.floor(pillH * 0.5))
	UIThemeV3.addBorderStroke(pill, style.border, if compact then 1.4 else 1.8, 0)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, padX)
	pad.PaddingRight = UDim.new(0, padX)
	pad.Parent = pill

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = pill

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.Size = UDim2.fromOffset(dotSize, dotSize)
	dot.BackgroundColor3 = style.dot
	dot.BorderSizePixel = 0
	dot.LayoutOrder = 1
	dot.ZIndex = zIndex + 1
	dot.Parent = pill
	UIThemeV3.addCorner(dot, dotSize)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.BackgroundTransparency = 1
	lbl.Font = UIThemeV3.FONTS.UI
	lbl.Text = style.symbol .. " " .. style.nameFr
	lbl.TextColor3 = style.text
	lbl.TextSize = textSize
	lbl.LayoutOrder = 2
	lbl.ZIndex = zIndex + 1
	lbl.Parent = pill

	return pill
end

function PortraitReveal.createMutationBadges(parent: Instance, mutations: { string }, sizeId: string?, compact: boolean?): Frame
	local isCompact = compact == true
	local baseZ: number = if parent:IsA("GuiObject") then ((parent :: GuiObject).ZIndex + 1) else 2
	local rowH = if isCompact then 22 else 28

	local row = Instance.new("Frame")
	row.Name = "MutationBadges"
	row.Size = UDim2.new(1, 0, 0, rowH)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ZIndex = baseZ
	row.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Wraps = true
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, if isCompact then 4 else 6)
	layout.Parent = row

	local order = 0
	local sortedMuts: { string } = Genetics.sortMutations(mutations)
	for _, mId in ipairs(sortedMuts) do
		local st = MUTATION_STYLES[mId]
		if st then
			order += 1
			createBadgePill(row, st, isCompact, baseZ + 1, order)
		end
	end

	if sizeId and sizeId ~= "Normal" then
		local szStyle = SIZE_STYLES[sizeId]
		if szStyle then
			order += 1
			createBadgePill(row, szStyle, isCompact, baseZ + 1, order)
		end
	end

	return row
end

----------------------------------------------------------------------
-- 4. Ecrans de revelation V3 plein écran (02 Eclosion & 04 Hybride)
----------------------------------------------------------------------

export type RevealCallbacks = {
	onPlaceCreature: (string) -> (),
	onToggleLock: (string) -> (),
	onOpenInventory: (string?) -> (),
	onOpenLab: (string?, string?) -> (),
	onContinue: () -> (),
	onModalVisibilityChanged: ((boolean) -> ())?,
}

local RevealOverlay = {}
RevealOverlay.__index = RevealOverlay

function PortraitReveal.newRevealOverlay(screenGui: ScreenGui, callbacks: RevealCallbacks): any
	local self: any = setmetatable({}, RevealOverlay)
	self.gui = screenGui
	self.callbacks = callbacks
	self.isShowing = false
	self.eggState = nil
	self.stopFX = nil
	self.currentCreatureId = nil :: string?
	self.currentLocked = false
	self.currentPlaced = false
	self.lockBtnHandle = nil :: UIThemeV3.V3ButtonHandle?
	self.placeBtnHandle = nil :: UIThemeV3.V3ButtonHandle?
	self.ctaBtnHandle = nil :: UIThemeV3.V3ButtonHandle?

	self:_build()
	self.overlay.Destroying:Connect(function()
		self:_stopFX()
	end)
	return self
end

function RevealOverlay._build(self: any)
	-- Bloqueur plein ecran (remplace la boite sombre V2 par un plein écran V3)
	local overlay = Instance.new("TextButton")
	overlay.Name = "RevealModalOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = C.SUN_DARK
	overlay.BackgroundTransparency = 0
	overlay.BorderSizePixel = 0
	overlay.Active = true
	overlay.AutoButtonColor = false
	overlay.Text = ""
	overlay.Visible = false
	overlay.ZIndex = 60
	overlay.Parent = self.gui

	-- Croix corail en haut a droite -> revient directement au terrain via onContinue
	local closeHandle = UIThemeV3.createCloseButton(overlay, function()
		self:close()
		if self.callbacks.onContinue then
			self.callbacks.onContinue()
		end
	end, 74)

	-- Grand nom blanc detoure bleu petrole en haut au centre (~11 % hauteur)
	local titleLbl, titleShadow =
		UIThemeV3.createOutlinedTitle(overlay, "", 40, UDim2.fromScale(0.5, 0.102), 68, "SpeciesTitle")

	-- Badge discret juste sous le titre si Nouvelle espece / Nouvelle recette / Gen. 2+
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBadgeBar"
	topBar.AnchorPoint = Vector2.new(0.5, 0.5)
	topBar.Position = UDim2.fromScale(0.5, 0.202)
	topBar.Size = UDim2.new(0.86, 0, 0, 24)
	topBar.BackgroundTransparency = 1
	topBar.ZIndex = 68
	topBar.Parent = overlay

	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Padding = UDim.new(0, 8)
	topLayout.Parent = topBar

	local stageContent = Instance.new("Frame")
	stageContent.Name = "StageContent"
	stageContent.AnchorPoint = Vector2.new(0.5, 0.5)
	stageContent.Position = UDim2.fromScale(0.5, 0.45)
	stageContent.Size = UDim2.fromScale(1, 1)
	stageContent.BackgroundTransparency = 1
	stageContent.ZIndex = 65
	stageContent.Parent = overlay
	Instance.new("UIAspectRatioConstraint", stageContent).AspectRatio = 1

	local infoPill, infoPillLbl = UIThemeV3.createPillTag(overlay, {
		name = "InfoPill",
		text = "",
		style = "notice",
		position = UDim2.fromScale(0.5, 0.744),
		anchorPoint = Vector2.new(0.5, 0.5),
		textSize = 23,
		zIndex = 68,
		minWidth = 0,
	})
	infoPill.Visible = false
	local pillMax = Instance.new("UISizeConstraint")
	pillMax.MaxSize = Vector2.new(610, 36)
	pillMax.Parent = infoPill
	infoPillLbl.TextColor3 = Color3.fromHex("B2FF83")
	local pad = infoPill:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingLeft = UDim.new(0, 37)
	end
	UIThemeV3.addCoin(infoPillLbl, 24)
	infoPillLbl.TextTruncate = Enum.TextTruncate.AtEnd

	-- Barre d'actions en bas (~89 % hauteur)
	local actionsBar = Instance.new("Frame")
	actionsBar.Name = "ActionsBar"
	actionsBar.AnchorPoint = Vector2.new(0.5, 0.5)
	actionsBar.Position = UDim2.fromScale(0.5, 0.89)
	actionsBar.Size = UDim2.new(0.94, 0, 0, 50)
	actionsBar.BackgroundTransparency = 1
	actionsBar.ZIndex = 70
	actionsBar.Parent = overlay

	local actionsLayout = Instance.new("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionsLayout.Padding = UDim.new(0, 10)
	actionsLayout.Parent = actionsBar

	self.overlay = overlay
	self.closeHandle = closeHandle
	self.titleLbl = titleLbl
	self.titleShadow = titleShadow
	self.topBar = topBar
	self.stageContent = stageContent
	self.infoPill = infoPill
	self.infoPillLbl = infoPillLbl
	self.actionsBar = actionsBar
end

function RevealOverlay._stopFX(self: any)
	local stop: (() -> ())? = self.stopFX
	if stop then
		stop()
		self.stopFX = nil
	end
end

function RevealOverlay._clearExceptLayout(self: any, container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if
			not child:IsA("UIListLayout")
			and not child:IsA("UIAspectRatioConstraint")
			and not child:IsA("UIPadding")
			and not child:IsA("UICorner")
			and not child:IsA("UIStroke")
		then
			child:Destroy()
		end
	end
end

function RevealOverlay._makeTopPill(self: any, text: string, bg: Color3, fg: Color3, order: number)
	local pill = Instance.new("TextLabel")
	pill.Name = "TopPill_" .. tostring(order)
	pill.Size = UDim2.new(0, 0, 0, 22)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = bg
	pill.BorderSizePixel = 0
	pill.Font = UIThemeV3.FONTS.UI
	pill.Text = text
	pill.TextColor3 = fg
	pill.TextSize = 12
	pill.LayoutOrder = order
	pill.ZIndex = 69
	pill.Parent = self.topBar
	UIThemeV3.addCorner(pill, 11)
	UIThemeV3.addBorderStroke(pill, C.INK, 1.8, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = pill
end

local function incomeText(creature: any, payload: any): string
	local incomeBi: any
	if payload.creatureIncomePerSec ~= nil then
		incomeBi = parseBig(payload.creatureIncomePerSec)
	else
		incomeBi = Genetics.computeCreatureIncomePerSec(creature, payload.profile, nil)
	end
	local incomeCompact = BigInt.formatCompactFloor(incomeBi)

	local rate = incomeCompact .. "/s"
	if payload.placementStatus == "INVENTORY_PLOT_FULL" or (not payload.placementStatus and not creature.slotIndex) then
		return "Dans le sac  ·  0/s"
	end

	return rate
end

function RevealOverlay._showTraits(self: any, creature: any, payload: any, primary: string?)
	local sorted = Genetics.sortMutations(creature.mutations)
	if primary then
		local style = MUTATION_STYLES[primary]
		local def = GameConfig.MUTATIONS[primary]
		local mult = tostring(def.multNum / def.multDen):gsub("%.", ",")
		local label = style.nameFr .. " ×" .. mult
		if #sorted > 1 then
			label ..= " +" .. (#sorted - 1)
		end
		self:_makeTopPill(label, style.bg, style.text, 1)
	end
	local size = SIZE_STYLES[creature.size]
	if size and creature.size ~= "Normal" then
		self:_makeTopPill(size.nameFr, C.IVORY, C.INK, 2)
	end
	if payload.isNewSpecies or payload.isNewRecipe then
		self:_makeTopPill(if payload.isNewSpecies then "Nouvelle espèce" else "Nouvelle recette", C.CTA_TOP, C.INK, 3)
	end
	local gen = tonumber(creature.generation) or 1
	if gen >= 2 and not primary then
		self:_makeTopPill("Gén. " .. gen, C.IVORY, C.INK, 4)
	end
end

function RevealOverlay.updateEggAction(self: any)
	if not self.eggState or not self.ctaBtnHandle then
		return
	end
	local action = self.eggState.guidance
	local label = "Voir le nid"
	if action and action.actionType == "hatch" then
		label = "Œuf suivant"
	elseif action and action.waitRemainingSec > 0 then
		label = "Voir le terrain"
	end
	self.ctaBtnHandle.setText(label)
end

function RevealOverlay._renderActionButtons(self: any, creature: any, payload: any)
	self:_clearExceptLayout(self.actionsBar)
	self.lockBtnHandle = nil
	self.placeBtnHandle = nil
	self.ctaBtnHandle = nil

	local creatureId = tostring(creature.id or "")
	local placementStatus = tostring(
		payload.placementStatus or (if creature.slotIndex ~= nil then "PLACED_ON_PLOT" else "INVENTORY_PLOT_FULL")
	)
	local isPlaced = (creature.slotIndex ~= nil) and (placementStatus ~= "INVENTORY_PLOT_FULL")
	self.currentPlaced = isPlaced
	self.currentLocked = (creature.locked == true)

	-- 1. Bouton compact bleu clair #79EDFF "Proteger" (etat mis a jour UNIQUEMENT via :updateCreatureLock)
	local lockHandle = UIThemeV3.createButton(self.actionsBar, {
		name = "LockButton",
		text = "Protéger",
		style = "blue",
		size = UDim2.fromOffset(132, 46),
		layoutOrder = 1,
		textSize = 15,
		cornerRadius = 12,
		zIndex = 71,
		useDisplayFont = false,
		onActivated = function()
			if creatureId ~= "" and self.callbacks.onToggleLock then
				self.callbacks.onToggleLock(creatureId)
			end
		end,
	})
	-- Pictogramme cadenas vectoriel natif a gauche du texte
	local lockIcon = UIThemeV3.createPictogram(lockHandle.button, "lock", 18, 74)
	lockIcon.AnchorPoint = Vector2.new(0, 0.5)
	lockIcon.Position = UDim2.new(0, 12, 0.5, 0)
	lockHandle.label.Position = UDim2.new(0, 34, 0, 0)
	lockHandle.label.Size = UDim2.new(1, -40, 1, 0)
	lockHandle.label.TextXAlignment = Enum.TextXAlignment.Left

	self.lockBtnHandle = lockHandle
	self:_applyLockVisual(self.currentLocked)

	-- 2. Petit bouton "Placer" si non place hors terrain plein (mis a jour uniquement via :updateCreaturePlaced)
	if not isPlaced and placementStatus ~= "INVENTORY_PLOT_FULL" then
		local placeHandle = UIThemeV3.createButton(self.actionsBar, {
			name = "PlaceButton",
			text = "Placer",
			style = "ivory",
			size = UDim2.fromOffset(96, 46),
			layoutOrder = 2,
			textSize = 15,
			cornerRadius = 12,
			zIndex = 71,
			useDisplayFont = false,
			onActivated = function()
				if self.currentPlaced then
					return
				end
				if creatureId ~= "" and self.callbacks.onPlaceCreature then
					self.callbacks.onPlaceCreature(creatureId)
				end
			end,
		})
		self.placeBtnHandle = placeHandle
	end

	-- 3. Un seul gros bouton CTA jaune portant la suite logique reelle
	local full = placementStatus == "INVENTORY_PLOT_FULL"
	self.eggState = if full then nil else payload.eggState
	local ctaLabel = if full then "Gérer la place" else payload.nextActionLabel or "Continuer"
	local ctaHandle = UIThemeV3.createButton(self.actionsBar, {
		name = "ContinueButton",
		text = ctaLabel,
		style = "cta",
		size = UDim2.fromOffset(214, 50),
		layoutOrder = 3,
		textSize = 20,
		cornerRadius = 13,
		zIndex = 71,
		useDisplayFont = true,
		onActivated = function()
			self:close()
			if full then
				self.callbacks.onOpenInventory(creatureId)
			elseif payload.onNextAction then
				payload.onNextAction()
			else
				self.callbacks.onContinue()
			end
		end,
	})
	self.ctaBtnHandle = ctaHandle

	self:updateEggAction()
end

function RevealOverlay._applyLockVisual(self: any, locked: boolean)
	local handle = self.lockBtnHandle
	if not handle or not handle.root or not handle.root.Parent then
		return
	end
	if locked then
		handle.setStyle("ivory")
		handle.setText("Protégé ✓")
	else
		handle.setStyle("blue")
		handle.setText("Protéger")
	end
end

function RevealOverlay.updateCreatureLock(self: any, creatureId: string, locked: boolean)
	if self.currentCreatureId ~= creatureId then
		return
	end
	self.currentLocked = locked == true
	self:_applyLockVisual(self.currentLocked)
end

function RevealOverlay.updateCreaturePlaced(self: any, creatureId: string, placed: boolean)
	if self.currentCreatureId ~= creatureId then
		return
	end
	self.currentPlaced = placed == true
	local handle = self.placeBtnHandle
	if handle and handle.root and handle.root.Parent then
		if self.currentPlaced then
			handle.setText("Placé ✓")
			handle.setEnabled(false)
		else
			handle.setStyle("ivory")
			handle.setText("Placer")
			handle.setEnabled(true)
		end
	end
end

local durations: { [string]: number } = { Golden = 1.12, Frozen = 1.22, Electric = 1.43, Galaxy = 1.84, Void = 2.56 }

function RevealOverlay._show(self: any, payload: any, fusion: boolean)
	if type(payload) ~= "table" or type(payload.creature) ~= "table" then
		return
	end
	local creature = payload.creature
	local settings = payload.settings or {}
	local reduced = payload.reducedMotion == true or settings.reducedMotion == true
	local fast = payload.fastReveal == true or settings.fastReveal == true
	local primary = CreatureVisuals.getDominantMutation(creature.mutations)
	local species = GameConfig.SPECIES[creature.speciesId]
	local first = payload.isNewSpecies or payload.isNewRecipe
	local rare = first and species and (species.category == "hybrid_t2" or species.sourceId == "egg_abyss")
	local hit = if reduced
		then 0
		elseif fast then 0.2
		elseif primary then durations[primary]
		elseif rare then 1.5
		elseif fusion then 0.98
		elseif first then 0.85
		else 0.45

	self:_stopFX()
	self:_clearExceptLayout(self.topBar)
	self:_clearExceptLayout(self.stageContent)
	self:_clearExceptLayout(self.actionsBar)
	self.eggState = nil
	self.infoPill.Visible = false
	self.currentCreatureId = tostring(creature.id or "")
	self.currentLocked = creature.locked == true
	self.currentPlaced = creature.slotIndex ~= nil
	UIThemeV3.setOutlinedTitleText(self.titleLbl, self.titleShadow, if fusion then "Fusion…" else "Éclosion…")
	self.overlay.Visible = true
	if not self.isShowing then
		self.isShowing = true
		if self.callbacks.onModalVisibilityChanged then
			self.callbacks.onModalVisibilityChanged(true)
		end
	end

	local stage = self.stageContent
	local actors: { ViewportFrame } = {}
	if not reduced then
		if fusion then
			for i = 1, 2 do
				local parent = if i == 1 then payload.parentA else payload.parentB
				local id = if parent
					then parent.speciesId
					elseif creature.parentSpecies then creature.parentSpecies[i]
					else nil
				local actor = PortraitReveal.createCreaturePortrait(stage, {
					speciesId = id or creature.speciesId,
					mutations = parent and parent.mutations or {},
					size = parent and parent.size or "Normal",
					transparentBg = true,
					yawDeg = if i == 1 then 24 else -24,
					zIndex = 9,
				})
				actor.AnchorPoint = Vector2.new(0.5, 0.5)
				actors[i] = actor
			end
		else
			local egg = PortraitReveal.createEggPortrait(stage, {
				eggId = payload.eggId or (species and species.sourceId) or "egg_meadow",
				arcCharged = payload.arcCharged == true or creature.arcCharged == true,
				transparentBg = true,
				zIndex = 9,
			})
			egg.AnchorPoint = Vector2.new(0.5, 0.5)
			actors[1] = egg
		end
	end

	local function present()
		local name = if species then species.nameFr else tostring(creature.speciesId)
		UIThemeV3.setOutlinedTitleText(self.titleLbl, self.titleShadow, name)
		local portrait = PortraitReveal.createCreaturePortrait(stage, {
			speciesId = creature.speciesId,
			mutations = creature.mutations or {},
			size = creature.size or "Normal",
			transparentBg = true,
			zIndex = 11,
			yawDeg = -9,
			spin = not reduced,
		})
		if primary == "Void" then
			portrait.Ambient = Color3.fromRGB(250, 238, 255)
			portrait.LightColor = Color3.new(1.45, 1.35, 1.6)
		end
		portrait.AnchorPoint = Vector2.new(0.5, 0.5)
		portrait.Position = UDim2.fromScale(0.5, 0.5)
		self:_showTraits(creature, payload, primary)
		self.infoPillLbl.Text = incomeText(creature, payload)
		self.infoPill.Visible = true
		self:_renderActionButtons(creature, payload)
		return portrait
	end
	local theme = primary or (if fusion then "Fusion" else "Hatch")
	self.stopFX = RevealFX.play(stage, theme, hit, actors, present, fusion, fast or reduced)
end

function RevealOverlay.showHatch(self: any, payload: any)
	self:_show(payload, false)
end

function RevealOverlay.showFusion(self: any, payload: any)
	self:_show(payload, true)
end

function RevealOverlay.isOpen(self: any): boolean
	return self.isShowing
end

function RevealOverlay.close(self: any)
	local wasShowing = self.isShowing
	self.isShowing = false
	self.eggState = nil
	self.overlay.Visible = false
	self.currentCreatureId = nil
	self.lockBtnHandle = nil
	self.placeBtnHandle = nil
	self.ctaBtnHandle = nil

	self:_stopFX()
	self:_clearExceptLayout(self.topBar)
	self:_clearExceptLayout(self.stageContent)
	self:_clearExceptLayout(self.actionsBar)
	self.infoPill.Visible = false

	if wasShowing and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(false)
	end
end

return PortraitReveal
