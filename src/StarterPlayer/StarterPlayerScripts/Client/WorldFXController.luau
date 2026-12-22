--!strict
--[[
	WorldFXController.luau
	Effets visuels locaux du monde 3D (client-only, mobile-safe, respecte reducedMotion) :
	- Cadrage camera d'arrivee calibre sur Planche.png (oeuf centre ~50 % X, ~41 % Y, avatar derriere
	  la camera donc ZERO obstruction), passant en CameraType.Custom des le premier mouvement ou glissement
	  camera du joueur (jamais verrouille ni collant a travers la carte)
	- Gains locaux discrets a la source (ref. 20 & 43) : petit "+X" dore toutes les 2.2 s max au-dessus
	  d'une creature active (0 en reducedMotion, pause si distance > 36 studs)
	- Creatures vivantes sur le terrain (respiration, clignement des yeux, regard expressif vers joueur/oeuf,
	  reactions joyeuses a la naissance/au toucher, LOD > 36 studs = pause, 0 mouvement si reducedMotion)
	- Animation de l'oeuf sur son socle + patte/bourgeon PeekingPaw + jauge EggProgressGui en temps reel
	- Experience electrique visible : apercu des socles compatibles (setConductorPreview), conduits de cuivre allumes,
	  arc double entre cornes, arc plongeant sur oeuf et banniere compacte
	- Un seul nom detaille a la fois (setFocusedCreature) & piste lumineuse guidee par guidance.targetWorldKey
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))
local buildGarden = require(script.Parent:WaitForChild("Garden"))
local PetMotion = require(script.Parent:WaitForChild("PetMotion"))
local Theme = require(script.Parent:WaitForChild("UIThemeV3"))
local dressCompanion = require(script.Parent:WaitForChild("Companions"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))

local LocalPlayer = Players.LocalPlayer

local WorldFXController = {}
WorldFXController.__index = WorldFXController

local LOD_ANIMATION_DISTANCE = 36
local GAZE_PLAYER_DISTANCE = 22
local MAX_GAZE_YAW = math.rad(26)
local COIN_POPUP_INTERVAL = 2.2

local MOVE_RELEASE_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.A] = true,
	[Enum.KeyCode.S] = true,
	[Enum.KeyCode.D] = true,
	[Enum.KeyCode.Up] = true,
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.Left] = true,
	[Enum.KeyCode.Right] = true,
	[Enum.KeyCode.Space] = true,
}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local WEATHER_LIGHTING: { [string]: { ambient: Color3, brightness: number, clockTime: number, orbColor: Color3 } } = {
	clear = {
		ambient = Color3.fromRGB(122, 128, 142),
		brightness = 1.82,
		clockTime = 14.8,
		orbColor = hex("#87CEEB"),
	},
	storm = {
		ambient = Color3.fromRGB(78, 96, 124),
		brightness = 1.55,
		clockTime = 16.4,
		orbColor = hex("#FFE14D"),
	},
	blizzard = {
		ambient = Color3.fromRGB(130, 162, 188),
		brightness = 1.95,
		clockTime = 11.2,
		orbColor = hex("#6FD8FF"),
	},
	boreal = {
		ambient = Color3.fromRGB(72, 68, 124),
		brightness = 1.45,
		clockTime = 19.6,
		orbColor = hex("#A66BFF"),
	},
}

type CachedPartInfo = {
	part: BasePart,
	relCF: CFrame,
	baseSize: Vector3,
	group: string,
}

type CreatureAnimEntry = {
	model: Model,
	rootPart: BasePart,
	headRelPos: Vector3,
	bones: {Bone}?,
	species: string,
	height: number,
	mutationFolder: Instance?,
	orbitPivot: CFrame?,
	hiddenEffects: {any}?,
	parts: { CachedPartInfo },
	phase: number,
	nextBlinkAt: number,
	blinkEndAt: number,
	currentYaw: number,
	scale: number,
	isNeutral: boolean,
}

type EggAnimEntry = {
	model: Model,
	rootPart: BasePart,
	parts: { { part: BasePart, relCF: CFrame, isPaw: boolean } },
	peekingPaw: BasePart?,
	phase: number,
	isNeutral: boolean,
}

local function classifyCreaturePart(part: BasePart, model: Model): string
	local name = part.Name
	if name == "Ember" or name == "Sprig" or name == "EmberCore" then return "crest" end
	if name == "MoonPearl" or name == "MoonGlint" then return "pearl" end
	if name == "VoidShard" then return "void" end
	if name:sub(1,16) == "GalaxyOrbitalSeg" then
		return "orbit"
	end
	if name == "Companion" or (part:FindFirstAncestor("MutationVisuals") and model:FindFirstChild("Companion")) then
		return "companion"
	end
	if name:sub(1,3) == "Eye" then
		return "eye"
	end
	if name == "Head" or part:GetAttribute("PreserveFace") then
		return "head"
	end
	if string.find(name, "Foot", 1, true)
		or string.find(name, "Leg", 1, true)
		or string.find(name, "Paw", 1, true)
		or string.find(name, "VoidBase", 1, true)
		or string.find(name, "VoidOuter", 1, true)
		or string.find(name, "FrozenFoot", 1, true)
	then
		return "grounded"
	end
	return "body"
end

local function hashPhase(str: string): number
	local sum = 0
	for i = 1, #str do
		sum += string.byte(str, i) * (i * 13)
	end
	return (sum % 628) / 100
end

function WorldFXController.new()
	local self = setmetatable({}, WorldFXController)
	self.reducedMotion = false
	self.currentWeather = "clear"
	self.myPlotIndex = nil :: number?
	self.tutorialStep = 0
	self.firstFusionDone = false
	self.hasGuidanceField = false
	self.guidanceTargetWorldKey = nil :: string?
	self.lastState = nil :: { [string]: any }?
	self.serverTimeBase = os.time()
	self.serverTimeClock = os.clock()
	self.initialCameraFocused = false

	-- Etat de la camera de presentation a l'arrivee (Scriptable devant le nid -> Custom des exploration)
	self.arrivalCamActive = false
	self.arrivalCamCFrame = nil :: CFrame?
	self.arrivalPending = false
	self._touchStartPos = nil :: Vector3?

	-- Gains locaux discrets a la source (max 1 toutes les 2.2 s)
	self.nextCoinPopupAt = os.clock() + COIN_POPUP_INTERVAL
	self.coinPopupCursor = 0

	self.arcStates = {} :: { [number]: { [string]: any } }
	self.arcContainers = {} :: { [number]: Folder }
	self.previewFolder = nil :: Folder?
	self.guideFolder = nil :: Folder?
	self.guideBeam = nil :: Beam?
	self.guideStartPart = nil :: Part?
	self.guideEndPart = nil :: Part?
	self.weatherPart = nil :: Part?
	self.blizzardEmitter = nil :: ParticleEmitter?
	self.stormEmitter = nil :: ParticleEmitter?

	self.focusedCreatureId = nil :: string?
	self.focusedModelRef = nil :: Model?
	self.creatureAnimCache = {} :: { [Model]: CreatureAnimEntry }
	self.eggAnimCache = {} :: { [Model]: EggAnimEntry }
	self.creatureReacts = {} :: { [string]: number } -- creatureId -> startClock

	local fxRoot = Workspace:FindFirstChild("MixAMonsterClientFX")
	if fxRoot then
		fxRoot:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "MixAMonsterClientFX"
	root.Parent = Workspace
	self.fxRoot = root
	task.spawn(function()
		local plaza = Workspace:WaitForChild("MixAMonsterWorld"):WaitForChild("CentralPlaza")
		local shop = plaza:WaitForChild("ShopKiosk")
		for _, id in GameConfig.EGG_ORDER do
			local egg = shop:WaitForChild("Display_"..id) :: Model
			egg:WaitForChild("Shell")
			dressCompanion(egg)
		end
	end)
	self.animateGarden = buildGarden(root)
	Lighting.FogColor = Color3.fromRGB(180, 226, 249)
	Lighting.ExposureCompensation = -0.3
	Lighting.FogStart = 48
	Lighting.FogEnd = 218
	Lighting.OutdoorAmbient = Color3.fromRGB(133, 134, 153)

	self:_initTutorialGuide()
	self:_initWeatherEmitter()
	self:_bindArrivalCameraRelease()
	self:_startUpdateLoop()

	return self
end

function WorldFXController:_initTutorialGuide()
	local folder = Instance.new("Folder")
	folder.Name = "TutorialGuide"
	folder.Parent = self.fxRoot

	local p0 = Instance.new("Part")
	p0.Name = "GuideStart"
	p0.Size = Vector3.new(0.4, 0.4, 0.4)
	p0.Transparency = 1
	p0.Anchored = true
	p0.CanCollide = false
	p0.CanQuery = false
	p0.Parent = folder
	local a0 = Instance.new("Attachment")
	a0.Parent = p0

	local p1 = Instance.new("Part")
	p1.Name = "GuideEnd"
	p1.Size = Vector3.new(0.8, 0.2, 0.8)
	p1.Color = hex("#3AD6FF")
	p1.Material = Enum.Material.Neon
	p1.Transparency = 1
	p1.Anchored = true
	p1.CanCollide = false
	p1.CanQuery = false
	p1.Shape = Enum.PartType.Cylinder
	p1.Parent = folder
	local a1 = Instance.new("Attachment")
	a1.Parent = p1

	local beam = Instance.new("Beam")
	beam.Name = "GuideTrail"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(hex("#FFAA33"), hex("#3AD6FF"))
	beam.Width0 = 0.55
	beam.Width1 = 0.75
	beam.LightEmission = 0.8
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 0.28),
		NumberSequenceKeypoint.new(1, 0.42),
	})
	beam.FaceCamera = false
	beam.Enabled = false
	beam.Parent = folder

	self.guideFolder = folder
	self.guideStartPart = p0
	self.guideEndPart = p1
	self.guideBeam = beam
end

function WorldFXController:_initWeatherEmitter()
	local wp = Instance.new("Part")
	wp.Name = "WeatherFXAnchor"
	wp.Size = Vector3.new(44, 1, 44)
	wp.Transparency = 1
	wp.Anchored = true
	wp.CanCollide = false
	wp.CanQuery = false
	wp.CastShadow = false
	wp.Parent = self.fxRoot

	local snow = Instance.new("ParticleEmitter")
	snow.Name = "BlizzardParticles"
	snow.Enabled = false
	snow.Color = ColorSequence.new(hex("#EDF8FF"), hex("#6FD8FF"))
	snow.Size = NumberSequence.new(0.28, 0.12)
	snow.Lifetime = NumberRange.new(2.2, 3.6)
	snow.Rate = 24
	snow.Speed = NumberRange.new(5, 9)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.SpreadAngle = Vector2.new(25, 25)
	snow.LightEmission = 0.35
	snow.Parent = wp

	local rain = Instance.new("ParticleEmitter")
	rain.Name = "StormParticles"
	rain.Enabled = false
	rain.Color = ColorSequence.new(hex("#93C5FD"), hex("#3AD6FF"))
	rain.Size = NumberSequence.new(0.16, 0.08)
	rain.Lifetime = NumberRange.new(0.8, 1.3)
	rain.Rate = 28
	rain.Speed = NumberRange.new(24, 34)
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.SpreadAngle = Vector2.new(8, 8)
	rain.LightEmission = 0.4
	rain.Parent = wp

	self.weatherPart = wp
	self.blizzardEmitter = snow
	self.stormEmitter = rain
end

function WorldFXController:_findWorld(): Folder?
	local w = Workspace:FindFirstChild("MixAMonsterWorld")
	return if w and w:IsA("Folder") then w else nil
end

function WorldFXController:_getPlotFolder(plotIndex: number): Folder?
	local w = self:_findWorld()
	if not w then
		return nil
	end
	local pf = w:FindFirstChild("Plot_" .. tostring(plotIndex))
	return if pf and pf:IsA("Folder") then pf else nil
end

function WorldFXController:_getLiveServerTime(): number
	return self.serverTimeBase + (os.clock() - self.serverTimeClock)
end

----------------------------------------------------------------------
-- Cadrage camera d'arrivee calibre sur Planche.png (50 % X, ~41 % Y)
-- Rend immediatement CameraType.Custom des mouvement ou glissement camera.
----------------------------------------------------------------------

function WorldFXController:_releaseArrivalCamera()
	self.arrivalPending = false
	local wasActive = self.arrivalCamActive
	self.arrivalCamActive = false
	self.arrivalCamCFrame = nil
	self._touchStartPos = nil

	local camera = Workspace.CurrentCamera
	if camera and wasActive then
		camera.CameraType = Enum.CameraType.Custom
		local char = LocalPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if hum then
			hum.CameraOffset = Vector3.zero
			camera.CameraSubject = hum
		end
	end
end

function WorldFXController:_bindArrivalCameraRelease()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if not self.arrivalCamActive then
			return
		end
		if not gameProcessed and input.UserInputType == Enum.UserInputType.Keyboard then
			if MOVE_RELEASE_KEYS[input.KeyCode] then
				self:_releaseArrivalCamera()
			end
		elseif not gameProcessed and input.UserInputType == Enum.UserInputType.Touch then
			self._touchStartPos = input.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if not self.arrivalCamActive then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				self:_releaseArrivalCamera()
			end
		elseif input.UserInputType == Enum.UserInputType.Touch and not gameProcessed then
			if self._touchStartPos then
				if (input.Position - self._touchStartPos).Magnitude >= 10 then
					self:_releaseArrivalCamera()
				end
			elseif input.Delta.Magnitude >= 3 then
				self:_releaseArrivalCamera()
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			self._touchStartPos = nil
		end
	end)

	LocalPlayer.CharacterRemoving:Connect(function()
		self:_releaseArrivalCamera()
	end)
end

function WorldFXController:syncCarried(state)
	self.carried = state.carried
	local carrying = state.carried
	local owned = {}
	for _, cr in state.profile.creatures do
		if not cr.locked then
			owned[cr.id] = cr
		end
	end
	for i = #carrying, 1, -1 do
		if not owned[carrying[i]] then
			table.remove(carrying, i)
		end
	end
	local signature = table.concat(carrying, "|")
	if signature == self.carrySignature then
		return
	end
	self.carrySignature = signature
	if self.companions then
		self.companions:Destroy()
		self.companions = nil
	end
	if #carrying == 0 then
		return
	end
	local group = Instance.new("Folder")
	group.Name = "LabCompanions"
	self.companions = group
	for i, id in carrying do
		local model = CreatureVisuals.createCreatureModel(owned[id])
		dressCompanion(model)
		for _, obj in model:GetDescendants() do
			if obj:IsA("BillboardGui") or obj:IsA("ClickDetector") then
				obj:Destroy()
			elseif obj:IsA("BasePart") then
				obj.CanQuery = false
				obj.CanCollide = false
				obj.CanTouch = false
			end
		end
		model:ScaleTo(0.78)
		model.Name = tostring(i)
		model.Parent = group
	end
	group.Parent = workspace
end

function WorldFXController:focusPlotArrival()
	self.arrivalPending = true
end

function WorldFXController:_tryFrameNest()
	local plot = self.myPlotIndex and self:_getPlotFolder(self.myPlotIndex)
	local nest = plot and plot:FindFirstChild("Slot_1", true)
	local camera = Workspace.CurrentCamera
	if not (nest and nest:IsA("BasePart") and camera) then
		return
	end

	local origin = nest.CFrame * CFrame.Angles(0, math.pi, 0) * CFrame.new(7, 0, -7)
	local large = self.lastState and self.lastState.profile and self.lastState.profile.upgrades.plotSlots > 4
	local eye = origin:PointToWorldSpace(if large then Vector3.new(0, 32, 25) else Vector3.new(0, 20.5, 18.5))
	local target = origin:PointToWorldSpace(Vector3.new(0, 0, if large then -1 else 3.3))
	self.arrivalCamCFrame = CFrame.lookAt(eye, target)
	self.arrivalCamActive = true
	self.arrivalPending = false
end

----------------------------------------------------------------------
-- Gains locaux discrets a la source (ref. 20 & 43)
-- 1 petit "+X" dore toutes les 2.2 s max, 0 en reducedMotion, pause > 36 studs
----------------------------------------------------------------------

function WorldFXController:_spawnLocalCoinPopup(pos: Vector3, text: string)
	local anchor = Instance.new("Part")
	anchor.Name = "LocalCoinGainFX"
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Position = pos
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Parent = self.fxRoot

	local bb = Instance.new("BillboardGui")
	bb.Name = "CoinGainBillboard"
	bb.Adornee = anchor
	bb.Size = UDim2.fromOffset(96, 28)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 0.2, 0)
	bb.MaxDistance = LOD_ANIMATION_DISTANCE
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = text
	lbl.TextColor3 = hex("#FFE45E")
	Theme.addCoin(lbl, 18)
	lbl.TextSize = 18
	lbl.TextTransparency = 0
	lbl.Parent = bb

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = hex("#143250")
	stroke.Thickness = 2
	stroke.Transparency = 0
	stroke.Parent = lbl

	local rise = TweenService:Create(anchor, TweenInfo.new(1.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = pos + Vector3.new(0, 1.75, 0),
	})
	local fadeText = TweenService:Create(lbl, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 0, false, 0.7), {
		TextTransparency = 1,
	})
	local fadeStroke = TweenService:Create(stroke, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In, 0, false, 0.7), {
		Transparency = 1,
	})
	rise:Play()
	fadeText:Play()
	fadeStroke:Play()

	task.delay(1.25, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

function WorldFXController:_tickLocalCoinPopups(nowClock: number, refPos: Vector3?)
	if self.reducedMotion or self.arrivalCamActive or nowClock < self.nextCoinPopupAt then
		return
	end
	self.nextCoinPopupAt = nowClock + COIN_POPUP_INTERVAL

	local state = self.lastState
	local profile = if state then state.profile else nil
	local plotIdx = self.myPlotIndex
	if not (state and profile and plotIdx) or state.isVisitingNeighbor == true then
		return
	end

	local pf = self:_getPlotFolder(plotIdx)
	local placedFolder = if pf then pf:FindFirstChild("PlacedCreatures") else nil
	if not placedFolder then
		return
	end

	local models = placedFolder:GetChildren()
	if #models == 0 then
		return
	end

	-- Index des donnees de creatures par id
	local crById: { [string]: any } = {}
	for _, cr in ipairs(profile.creatures or {}) do
		if cr.slotIndex ~= nil and type(cr.id) == "string" then
			crById[cr.id] = cr
		end
	end

	local eligible: { { model: Model, creature: any, pos: Vector3 } } = {}
	for _, child in ipairs(models) do
		if child:IsA("Model") and child.PrimaryPart then
			local pos = child.PrimaryPart.Position
			local dist = if refPos then (pos - refPos).Magnitude else 0
			if dist <= LOD_ANIMATION_DISTANCE then
				local cid = tostring(child:GetAttribute("CreatureId") or child.Name)
				local cr = crById[cid]
				if cr then
					local sizeId = tostring(cr.size or "Normal")
					local yLift = if sizeId == "Titanic" then 4.2 elseif sizeId == "Tiny" then 2.2 else 3.0
					table.insert(eligible, {
						model = child,
						creature = cr,
						pos = pos + Vector3.new(0, yLift, 0),
					})
				end
			end
		end
	end

	if #eligible == 0 then
		return
	end

	self.coinPopupCursor = (self.coinPopupCursor % #eligible) + 1
	local picked = eligible[self.coinPopupCursor]
	local ok, incBi = pcall(Genetics.computeCreatureIncomePerSec, picked.creature, profile, {
		effectiveWeather = state.effectiveWeather or "clear",
		plotArcActive = state.myArcActive == true,
	})
	if not (ok and incBi) or BigInt.isZero(incBi) then
		return
	end

	-- Gain regroupe sur l'intervalle (~2 s) pour un chiffre propre et fidele
	local chunkBi = BigInt.mulSmall(incBi, 2)
	local formatted = BigInt.formatCompactFloor(chunkBi)
	self:_spawnLocalCoinPopup(picked.pos, "+" .. formatted)
end

----------------------------------------------------------------------
-- Piste lumineuse discrete (guidance.targetWorldKey ou fallback tutoriel)
----------------------------------------------------------------------

function WorldFXController:_getGuideTargetPosition(): Vector3?
	local w = self:_findWorld()
	if not w then
		return nil
	end

	local key: string? = nil
	if self.hasGuidanceField then
		key = self.guidanceTargetWorldKey
	else
		if not self.firstFusionDone and self.tutorialStep < 3 then
			if self.tutorialStep == 0 or self.tutorialStep == 1 then
				key = "incubator"
			elseif self.tutorialStep == 2 then
				key = "lab"
			end
		end
	end

	if not key or key == "" then
		return nil
	end

	if key == "incubator" then
		if self.myPlotIndex then
			local pf = self:_getPlotFolder(self.myPlotIndex)
			local inc = pf and pf:FindFirstChild("IncubatingEggs") and pf.IncubatingEggs:FindFirstChildWhichIsA("Model")
			inc = inc and inc.PrimaryPart
			if inc and inc:IsA("BasePart") then
				return inc.Position + Vector3.new(0, 0.85, 0)
			end
		end
	elseif key == "lab" then
		local plaza = w:FindFirstChild("CentralPlaza")
		local lab = if plaza then plaza:FindFirstChild("FusionLab") else nil
		local console = if lab then lab:FindFirstChild("LabConsole") else nil
		if console and console:IsA("BasePart") then
			return console.Position + Vector3.new(0, 0.5, 0)
		end
	elseif key == "shop" then
		local plaza = w:FindFirstChild("CentralPlaza")
		local shop = if plaza then plaza:FindFirstChild("ShopKiosk") else nil
		local counter = if shop then shop:FindFirstChild("ShopCounter") else nil
		if counter and counter:IsA("BasePart") then
			return counter.Position + Vector3.new(0, 0.5, 0)
		end
	elseif key == "beacon" then
		if self.myPlotIndex then
			local pf = self:_getPlotFolder(self.myPlotIndex)
			local beacon = if pf then pf:FindFirstChild("WeatherBeaconTower") else nil
			if beacon and beacon:IsA("BasePart") then
				return beacon.Position + Vector3.new(0, -1.5, 0)
			end
		end
	end

	return nil
end

----------------------------------------------------------------------
-- Cible active : un seul nom detaille a la fois
----------------------------------------------------------------------

function WorldFXController:_findCreatureModelById(creatureId: string): Model?
	local w = self:_findWorld()
	if not w then
		return nil
	end
	for plotIdx = 1, GameConfig.MAX_PLOTS_IN_WORLD do
		local pf = w:FindFirstChild("Plot_" .. tostring(plotIdx))
		local placed = if pf then pf:FindFirstChild("PlacedCreatures") else nil
		if placed then
			local mdl = placed:FindFirstChild(creatureId)
			if mdl and mdl:IsA("Model") then
				return mdl
			end
		end
	end
	return nil
end

function WorldFXController:setFocusedCreature(creatureId: string?)
	if self.focusedModelRef and self.focusedModelRef.Parent then
		CreatureVisuals.setBillboardDetailed(self.focusedModelRef, false)
	end
	self.focusedModelRef = nil
	self.focusedCreatureId = if type(creatureId) == "string" and #creatureId > 0 then creatureId else nil

	if self.focusedCreatureId then
		local mdl = self:_findCreatureModelById(self.focusedCreatureId)
		if mdl then
			self.focusedModelRef = mdl
			CreatureVisuals.setBillboardDetailed(mdl, true)
		end
	end
end

----------------------------------------------------------------------
-- Experience Electrique : Apercu socles + Conduits + Arc actif
----------------------------------------------------------------------

function WorldFXController:_setConduitsArcLit(plotId: number, lit: boolean, incubatorCovered: boolean)
	local pf = self:_getPlotFolder(plotId)
	if not pf then
		return
	end
	local conduits = pf:FindFirstChild("CopperConduits")
	if not conduits then
		return
	end
	conduits:SetAttribute("ArcLit", lit)
	for _, desc in ipairs(conduits:GetChildren()) do
		if desc:IsA("BasePart") and string.sub(desc.Name, -5) == "_Glow" then
			if lit then
				desc.Color = if incubatorCovered then hex("#FFE14D") else hex("#3AD6FF")
				desc.Transparency = 0.08
			else
				local baseCol = desc:GetAttribute("BaseColor")
				local baseTr = desc:GetAttribute("BaseTransparency")
				desc.Color = if typeof(baseCol) == "Color3" then baseCol else hex("#FFAA33")
				desc.Transparency = if type(baseTr) == "number" then baseTr else 0.82
			end
		end
	end
end

function WorldFXController:setConductorPreview(creatureId: string?, currentSlotIndex: number?)
	if self.previewFolder then
		self.previewFolder:Destroy()
		self.previewFolder = nil
	end

	if not creatureId or not self.myPlotIndex then
		return
	end

	local pf = self:_getPlotFolder(self.myPlotIndex)
	local state = self.lastState
	local profile = if state then state.profile else nil
	if not pf or not profile or type(profile.creatures) ~= "table" then
		return
	end

	local selectedCr: any = nil
	for _, cr in ipairs(profile.creatures) do
		if cr.id == creatureId then
			selectedCr = cr
			break
		end
	end
	if not selectedCr then
		return
	end

	local spDef = GameConfig.SPECIES and GameConfig.SPECIES[selectedCr.speciesId]
	if not (spDef and spDef.isConductive == true) then
		return
	end

	local slotsFolder = pf:FindFirstChild("Slots")
	if not slotsFolder then
		return
	end

	local previewFolder = Instance.new("Folder")
	previewFolder.Name = "ConductorPreview"
	previewFolder.Parent = self.fxRoot
	self.previewFolder = previewFolder

	local unlockedSlots = (profile.upgrades and tonumber(profile.upgrades.plotSlots)) or GameConfig.STARTING_PLOT_SLOTS or 4
	local occupiedSlots: { [number]: string } = {}
	local otherConductors: { { id: string, slotIndex: number, size: string, offset: Vector3 } } = {}

	for _, cr in ipairs(profile.creatures) do
		if cr.slotIndex ~= nil then
			occupiedSlots[cr.slotIndex] = cr.id
			if cr.id ~= creatureId then
				local oSp = GameConfig.SPECIES and GameConfig.SPECIES[cr.speciesId]
				local off = GameConfig.PLOT_SLOT_OFFSETS[cr.slotIndex]
				if oSp and oSp.isConductive == true and off then
					table.insert(otherConductors, {
						id = cr.id,
						slotIndex = cr.slotIndex,
						size = tostring(cr.size or "Normal"),
						offset = off,
					})
				end
			end
		end
	end

	for _, egg in profile.pendingEggs do
		if egg.slotIndex then
			occupiedSlots[egg.slotIndex] = egg.eggInstanceId
		end
	end
	local arcRadius = GameConfig.ARC_EGG_RADIUS
	local baseMaxDist = GameConfig.ARC_MAX_DISTANCE or 18
	local titanicBonus = GameConfig.ARC_TITANIC_BONUS or 4
	local selectedIsTitanic = tostring(selectedCr.size or "Normal") == "Titanic"

	local bestPartnerSlot: number? = nil
	local bestTargetSlot: number? = nil
	local bestScore = -1

	local function addSlotRingHighlight(slotPad: BasePart, color: Color3, isIdeal: boolean)
		local halo = Instance.new("Part")
		halo.Name = "ConductorSlotPreview_" .. slotPad.Name
		halo.Size = Vector3.new(0.16, 6.25, 6.25)
		halo.CFrame = slotPad.CFrame * CFrame.new(0, -0.04, 0) * CFrame.Angles(0, 0, math.rad(90))
		halo.Color = color
		halo.Material = Enum.Material.Neon
		halo.Shape = Enum.PartType.Cylinder
		halo.Transparency = if isIdeal then 0.14 else 0.3
		halo.Anchored = true
		halo.CanCollide = false
		halo.CanQuery = false
		halo.CastShadow = false
		halo.Parent = previewFolder
	end

	if #otherConductors == 0 then
		for sIdx = 1, math.min(4, unlockedSlots) do
			if sIdx ~= currentSlotIndex then
				local pad = slotsFolder:FindFirstChild("Slot_" .. tostring(sIdx))
				if pad and pad:IsA("BasePart") then
					addSlotRingHighlight(pad, hex("#3AD6FF"), false)
				end
			end
		end
		return
	end

	for sIdx = 1, unlockedSlots do
		local slotOff = GameConfig.PLOT_SLOT_OFFSETS[sIdx]
		local pad = slotsFolder:FindFirstChild("Slot_" .. tostring(sIdx))
		if slotOff and pad and pad:IsA("BasePart") then
			local compatible = false
			local coversIncubator = false
			local matchedPartnerSlot: number? = nil
			local matchedDist = math.huge

			for _, other in ipairs(otherConductors) do
				if other.slotIndex ~= sIdx then
					local maxD = baseMaxDist + (if selectedIsTitanic or other.size == "Titanic" then titanicBonus else 0)
					local d = (slotOff - other.offset).Magnitude
					if d <= maxD then
						compatible = true
						local mid = (slotOff + other.offset) * 0.5
						local covers = false
						for _, egg in profile.pendingEggs do
							if
								egg.slotIndex
								and (mid - GameConfig.PLOT_SLOT_OFFSETS[egg.slotIndex]).Magnitude <= arcRadius
							then
								covers = true
								break
							end
						end
						if covers then
							coversIncubator = true
						end
						if (covers and not matchedPartnerSlot) or d < matchedDist then
							matchedDist = d
							matchedPartnerSlot = other.slotIndex
						end
					end
				end
			end

			if compatible then
				addSlotRingHighlight(pad, if coversIncubator then hex("#FFE14D") else hex("#3AD6FF"), coversIncubator)

				local isFree = (occupiedSlots[sIdx] == nil) or (sIdx == currentSlotIndex)
				local score = (if isFree then 1000 else 100) + (if coversIncubator then 500 else 0) - matchedDist
				if sIdx ~= currentSlotIndex and score > bestScore and matchedPartnerSlot then
					bestScore = score
					bestTargetSlot = sIdx
					bestPartnerSlot = matchedPartnerSlot
				end
			end
		end
	end

	if bestPartnerSlot and bestTargetSlot then
		local padA = slotsFolder:FindFirstChild("Slot_" .. tostring(bestPartnerSlot))
		local padB = slotsFolder:FindFirstChild("Slot_" .. tostring(bestTargetSlot))
		if padA and padA:IsA("BasePart") and padB and padB:IsA("BasePart") then
			local pA = Instance.new("Part")
			pA.Name = "PreviewAnchorA"
			pA.Size = Vector3.new(0.3, 0.3, 0.3)
			pA.Position = padA.Position + Vector3.new(0, 2.8, 0)
			pA.Transparency = 1
			pA.Anchored = true
			pA.CanCollide = false
			pA.CanQuery = false
			pA.Parent = previewFolder
			local attA = Instance.new("Attachment")
			attA.Parent = pA

			local pB = Instance.new("Part")
			pB.Name = "PreviewAnchorB"
			pB.Size = Vector3.new(0.3, 0.3, 0.3)
			pB.Position = padB.Position + Vector3.new(0, 2.8, 0)
			pB.Transparency = 1
			pB.Anchored = true
			pB.CanCollide = false
			pB.CanQuery = false
			pB.Parent = previewFolder
			local attB = Instance.new("Attachment")
			attB.Parent = pB

			local previewBeam = Instance.new("Beam")
			previewBeam.Name = "PreviewArcBeam"
			previewBeam.Attachment0 = attA
			previewBeam.Attachment1 = attB
			previewBeam.Color = ColorSequence.new(hex("#3AD6FF"), hex("#FFE14D"))
			previewBeam.Width0 = 0.32
			previewBeam.Width1 = 0.32
			previewBeam.CurveSize0 = 1.2
			previewBeam.CurveSize1 = -1.2
			previewBeam.FaceCamera = true
			previewBeam.LightEmission = 0.9
			previewBeam.Transparency = NumberSequence.new(0.32)
			previewBeam.Segments = 12
			previewBeam.Parent = previewFolder
		end
	end
end

local function findBestHornAttachment(model: Model): Attachment?
	local head = model:FindFirstChild("Head")
	if head then
		local hl = head:FindFirstChild("HornLeftAttachment")
		if hl and hl:IsA("Attachment") then
			return hl
		end
		local hr = head:FindFirstChild("HornRightAttachment")
		if hr and hr:IsA("Attachment") then
			return hr
		end
		local ha = head:FindFirstChild("HeadAttachment")
		if ha and ha:IsA("Attachment") then
			return ha
		end
	end
	local body = model:FindFirstChild("Body")
	if body then
		local ba = body:FindFirstChild("BodyAttachment")
		if ba and ba:IsA("Attachment") then
			return ba
		end
	end
	local primary = model.PrimaryPart
	if primary then
		local ra = primary:FindFirstChild("RootAttachment")
		if ra and ra:IsA("Attachment") then
			return ra
		end
	end
	return nil
end

function WorldFXController:_clearArcVisual(plotId: number)
	local existing = self.arcContainers[plotId]
	if existing then
		existing:Destroy()
		self.arcContainers[plotId] = nil
	end
	self:_setConduitsArcLit(plotId, false, false)
end

function WorldFXController:_rebuildArcVisual(plotId: number)
	self:_clearArcVisual(plotId)

	local arcState = self.arcStates[plotId]
	if not arcState or arcState.active ~= true then
		return
	end

	local pf = self:_getPlotFolder(plotId)
	if not pf then
		return
	end
	local placedFolder = pf:FindFirstChild("PlacedCreatures")
	if not placedFolder then
		return
	end

	local modelA = if arcState.creatureAId then placedFolder:FindFirstChild(tostring(arcState.creatureAId)) else nil
	local modelB = if arcState.creatureBId then placedFolder:FindFirstChild(tostring(arcState.creatureBId)) else nil
	if not (modelA and modelA:IsA("Model") and modelB and modelB:IsA("Model")) then
		return
	end

	local attA = findBestHornAttachment(modelA)
	local attB = findBestHornAttachment(modelB)
	if not attA or not attB then
		return
	end

	local inZone = arcState.incubatorInZone == true
	local bonusPct = tonumber(arcState.bonusElectricPct) or (if inZone then 35 else 0)

	self:_setConduitsArcLit(plotId, true, inZone)

	local container = Instance.new("Folder")
	container.Name = "ConductiveArc_Plot_" .. tostring(plotId)
	container:SetAttribute("CreatureAId", tostring(arcState.creatureAId))
	container:SetAttribute("CreatureBId", tostring(arcState.creatureBId))
	container.Parent = self.fxRoot
	self.arcContainers[plotId] = container

	local reduced = self.reducedMotion

	local beamCore = Instance.new("Beam")
	beamCore.Name = "ArcCoreBeam"
	beamCore.Attachment0 = attA
	beamCore.Attachment1 = attB
	beamCore.Color = ColorSequence.new(Color3.new(1, 1, 1), hex("#FFE14D"))
	beamCore.Width0 = 0.26
	beamCore.Width1 = 0.26
	beamCore.CurveSize0 = 1.5
	beamCore.CurveSize1 = -1.5
	beamCore.FaceCamera = true
	beamCore.LightEmission = 1
	beamCore.Transparency = NumberSequence.new(0.05)
	beamCore.Segments = 14
	beamCore.Parent = container

	local beamHalo = Instance.new("Beam")
	beamHalo.Name = "ArcHaloBeam"
	beamHalo.Attachment0 = attA
	beamHalo.Attachment1 = attB
	beamHalo.Color = ColorSequence.new(hex("#3AD6FF"), hex("#FFE14D"))
	beamHalo.Width0 = 0.88
	beamHalo.Width1 = 0.88
	beamHalo.CurveSize0 = 1.7
	beamHalo.CurveSize1 = -1.7
	beamHalo.FaceCamera = true
	beamHalo.LightEmission = 0.9
	beamHalo.Transparency = NumberSequence.new(0.45)
	beamHalo.Segments = 14
	beamHalo.Parent = container

	local posA = attA.WorldPosition
	local posB = attB.WorldPosition
	local midPos = (posA + posB) * 0.5
	local groundY = 0.14
	local plotGround = pf:FindFirstChild("PlotGround")
	if plotGround and plotGround:IsA("BasePart") then
		groundY = plotGround.Position.Y + plotGround.Size.Y * 0.5 + 0.12
	end
	local midGround = Vector3.new(midPos.X, groundY, midPos.Z)

	local midAnchor = Instance.new("Part")
	midAnchor.Name = "ArcMidAnchor"
	midAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
	midAnchor.Position = midPos + Vector3.new(0, 0.55, 0)
	midAnchor.Transparency = 1
	midAnchor.Anchored = true
	midAnchor.CanCollide = false
	midAnchor.CanQuery = false
	midAnchor.Parent = container
	local midAtt = Instance.new("Attachment")
	midAtt.Parent = midAnchor

	local radius = GameConfig.ARC_EGG_RADIUS
	local segCount = 16
	local segLen = (2 * math.pi * radius) / segCount * 0.82
	for i = 0, segCount - 1 do
		local a = (i / segCount) * math.pi * 2
		local p = midGround + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local seg = Instance.new("Part")
		seg.Name = "ArcZoneRing_" .. tostring(i)
		seg.Size = Vector3.new(0.22, 0.1, segLen)
		seg.CFrame = CFrame.new(p) * CFrame.Angles(0, -a, 0)
		seg.Color = if inZone then (if i % 2 == 0 then hex("#FFE14D") else hex("#3AD6FF")) else hex("#3AD6FF")
		seg.Material = Enum.Material.Neon
		seg.Transparency = if inZone then (if reduced then 0.35 else 0.22) else 0.52
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CastShadow = false
		seg.Parent = container
	end

	local eggs = pf:FindFirstChild("IncubatingEggs")
	if inZone and eggs then
		for _, egg in eggs:GetChildren() do
			if not egg:IsA("Model") or not egg.PrimaryPart or egg:GetAttribute("ArcCharged") ~= true then
				continue
			end
			local attach = egg.PrimaryPart:FindFirstChild("RootAttachment")
				or egg.PrimaryPart:FindFirstChildWhichIsA("Attachment")
			if not attach then
				continue
			end
			local feed = Instance.new("Beam")
			feed.Attachment0 = midAtt
			feed.Attachment1 = attach
			feed.Color = ColorSequence.new(hex("#FFE14D"), hex("#3AD6FF"))
			feed.Width0 = 0.24
			feed.Width1 = 0.44
			feed.FaceCamera = true
			feed.LightEmission = 1
			feed.Parent = container
		end
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "ArcBanner"
	bb.Adornee = midAnchor
	bb.Size = UDim2.fromOffset(216, 30)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 1.85, 0)
	bb.MaxDistance = 55
	bb.LightInfluence = 0
	bb.Parent = midAnchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = hex("#173651")
	lbl.BackgroundTransparency = 0.08
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = if inZone
		then string.format("Arc actif · Électrique +%d %%", math.floor(bonusPct))
		else "Arc actif · Pose un œuf"
	lbl.TextColor3 = if inZone then hex("#FFE14D") else hex("#79EDFF")
	lbl.TextSize = 12
	lbl.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 9)
	c.Parent = lbl
	local st = Instance.new("UIStroke")
	st.Color = if inZone then hex("#FFE14D") else hex("#79EDFF")
	st.Thickness = 1.6
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = lbl
end

----------------------------------------------------------------------
-- Creatures vivantes & Oeufs animes (LOD > 36 studs = pause, 0 si reducedMotion)
----------------------------------------------------------------------

local function restoreCreatureNeutral(entry: CreatureAnimEntry)
	if entry.isNeutral then
		return
	end
	local rootCF = entry.rootPart.CFrame
	for _, pInfo in ipairs(entry.parts) do
		if pInfo.part.Parent then
			pInfo.part.CFrame = rootCF * pInfo.relCF
			pInfo.part.Size = pInfo.baseSize
		end
	end
	if entry.bones then
		PetMotion.reset(entry.bones)
	end
	entry.currentYaw = 0
	entry.isNeutral = true
end

function WorldFXController:_ensureCreatureAnimEntry(model: Model): CreatureAnimEntry?
	local cached = self.creatureAnimCache[model]
	local folder = model:FindFirstChild("MutationVisuals")
	if cached then
		if folder == cached.mutationFolder then
			return cached
		end
		restoreCreatureNeutral(cached)
	end
	local rootPart = model.PrimaryPart
	if
		not (rootPart and rootPart:IsA("BasePart") and model:FindFirstChild("Head") and model:FindFirstChild("Body"))
	then
		return nil
	end
	local bones = if cached then cached.bones else nil
	if not cached then
		local card = model:FindFirstChild("CompactCard", true)
		if card and card:FindFirstChild("Rate") then
			Theme.addCoin(card.Rate, 15)
		end
		local mesh = dressCompanion(model)
		if mesh then
			bones = PetMotion.bind(mesh)
		end
	end
	local rootCF = rootPart.CFrame
	local head = model:FindFirstChild("Head")
	local headRelPos = if head and head:IsA("BasePart")
		then rootCF:PointToObjectSpace(head.Position)
		else Vector3.new(0, 2.1, 0)

	local parts: { CachedPartInfo } = {}
	for _, desc in ipairs(model:GetDescendants()) do
		if
			desc:IsA("BasePart")
			and desc ~= rootPart
			and desc.Name ~= "Hitbox"
			and desc.Name ~= "ContactShadow"
			and desc.Transparency < 1
		then
			table.insert(parts, {
				part = desc,
				relCF = rootCF:ToObjectSpace(desc.CFrame),
				baseSize = desc.Size,
				group = classifyCreaturePart(desc, model),
			})
		end
	end

	local sizeId = tostring(model:GetAttribute("Size") or "Normal")
	local scale = if sizeId == "Titanic" then 1.55 elseif sizeId == "Tiny" then 0.72 else 1.0
	local now = os.clock()
	local ph = hashPhase(tostring(model:GetAttribute("CreatureId") or model.Name))
	local entry: CreatureAnimEntry = {
		model = model,
		rootPart = rootPart,
		headRelPos = headRelPos,
		bones = bones,
		species = tostring(model:GetAttribute("SpeciesId")),
		height = model:GetAttribute("VisualSize").Y,
		mutationFolder = folder,
		orbitPivot = if folder then folder:GetAttribute("OrbitPivot") else nil,
		parts = parts,
		phase = ph,
		nextBlinkAt = now + 2.0 + (ph % 3.0),
		blinkEndAt = 0,
		currentYaw = 0,
		scale = scale,
		isNeutral = true,
	}
	self.creatureAnimCache[model] = entry
	return entry
end

function WorldFXController:_ensureEggAnimEntry(model: Model): EggAnimEntry?
	local cached = self.eggAnimCache[model]
	if cached then
		return cached
	end
	local rootPart = model.PrimaryPart
	if not (rootPart and rootPart:IsA("BasePart")) then
		return nil
	end
	if not model:FindFirstChild("Shell") then
		return nil
	end
	local eggMesh = dressCompanion(model)
	local rootCF = rootPart.CFrame
	local parts: { { part: BasePart, relCF: CFrame, isPaw: boolean } } = {}
	local peekingPaw: BasePart? = nil

	for _, desc in ipairs(model:GetDescendants()) do
		if
			desc:IsA("BasePart")
			and desc ~= rootPart
			and desc.Name ~= "Hitbox"
			and (not eggMesh or desc.Transparency < 1)
		then
			local isPaw = (desc.Name == "PeekingPaw")
			if isPaw then
				peekingPaw = desc
			end
			table.insert(parts, {
				part = desc,
				relCF = rootCF:ToObjectSpace(desc.CFrame),
				isPaw = isPaw,
			})
		end
	end

	local entry: EggAnimEntry = {
		model = model,
		rootPart = rootPart,
		parts = parts,
		peekingPaw = peekingPaw,
		phase = hashPhase(model.Name),
		isNeutral = true,
	}
	self.eggAnimCache[model] = entry
	return entry
end

local function restoreEggNeutral(entry: EggAnimEntry)
	if entry.isNeutral then
		return
	end
	local rootCF = entry.rootPart.CFrame
	for _, pInfo in ipairs(entry.parts) do
		if pInfo.part.Parent then
			pInfo.part.CFrame = rootCF * pInfo.relCF
		end
	end
	entry.isNeutral = true
end

function WorldFXController:_updateLivingWorld(dt: number, nowClock: number, refPos: Vector3?)
	local w = self:_findWorld()
	if not w then
		return
	end

	local nowServer = self:_getLiveServerTime()
	local reduced = self.reducedMotion

	for mdl in pairs(self.creatureAnimCache) do
		if not mdl.Parent then
			self.creatureAnimCache[mdl] = nil
		end
	end
	for mdl in pairs(self.eggAnimCache) do
		if not mdl.Parent then
			self.eggAnimCache[mdl] = nil
		end
	end

	if self.focusedCreatureId and (not self.focusedModelRef or not self.focusedModelRef.Parent) then
		local fresh = self:_findCreatureModelById(self.focusedCreatureId)
		if fresh then
			self.focusedModelRef = fresh
			CreatureVisuals.setBillboardDetailed(fresh, true)
		end
	end

	local hrp = if LocalPlayer.Character then LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local playerPos: Vector3? = if hrp and hrp:IsA("BasePart") then hrp.Position else nil

	for plotIdx = 1, GameConfig.MAX_PLOTS_IN_WORLD do
		local pf = w:FindFirstChild("Plot_" .. tostring(plotIdx))
		if not pf then
			continue
		end

		-- A. Oeufs sur son socle : jauge en temps reel, PeekingPaw et oscillation vivante
		local incubatingEggPos: Vector3? = nil
		local eggsFolder = pf:FindFirstChild("IncubatingEggs")
		if eggsFolder then
			for _, eggMdl in ipairs(eggsFolder:GetChildren()) do
				if eggMdl:IsA("Model") and eggMdl.PrimaryPart then
					local eggPos = eggMdl.PrimaryPart.Position
					local readyAt = tonumber(eggMdl:GetAttribute("ReadyAt")) or 0
					local remaining = readyAt - nowServer
					local isReady = remaining <= 0
					if not isReady and not incubatingEggPos then
						incubatingEggPos = eggPos + Vector3.new(0, 1.4, 0)
					end

					local dist = if refPos then (eggPos - refPos).Magnitude else 0
					local entry = self:_ensureEggAnimEntry(eggMdl)
					if entry then
						if entry.peekingPaw and entry.peekingPaw.Parent then
							entry.peekingPaw.Transparency = if isReady then 0 else 1
						end

						if reduced or dist > LOD_ANIMATION_DISTANCE then
							restoreEggNeutral(entry)
						else
							local rootCF = entry.rootPart.CFrame
							local tiltAngle = 0
							local bobY = 0
							if isReady then
								local beat = math.max(0, math.sin(nowClock * 2.4 + entry.phase))
								tiltAngle = math.sin(nowClock * 9.0 + entry.phase) * math.rad(7.5) * beat
								bobY = math.abs(math.sin(nowClock * 4.5 + entry.phase)) * 0.08 * beat
							else
								tiltAngle = math.sin(nowClock * 2.6 + entry.phase) * math.rad(2.0)
								bobY = math.sin(nowClock * 2.2 + entry.phase) * 0.03
							end
							local wobbleCF = CFrame.new(0, bobY, 0) * CFrame.Angles(0, 0, tiltAngle)
							local pawWiggle = if isReady
								then CFrame.new(math.sin(nowClock * 8.5 + entry.phase) * 0.09, 0, -math.abs(math.sin(nowClock * 6.0)) * 0.14)
									* CFrame.Angles(0, math.sin(nowClock * 8.5) * math.rad(16), 0)
								else CFrame.identity

							for _, pInfo in ipairs(entry.parts) do
								if pInfo.part.Parent then
									if pInfo.isPaw then
										pInfo.part.CFrame = rootCF * pInfo.relCF * pawWiggle
									else
										pInfo.part.CFrame = rootCF * wobbleCF * pInfo.relCF
									end
								end
							end
							entry.isNeutral = false
						end
					end
				end
			end
		end

		-- B. Creatures vivantes sur le terrain (LOD > 36 studs = pause, 0 si reducedMotion)
		local placedFolder = pf:FindFirstChild("PlacedCreatures")
		if placedFolder then
			for _, crMdl in ipairs(placedFolder:GetChildren()) do
				if crMdl:IsA("Model") and crMdl.PrimaryPart then
					local entry = self:_ensureCreatureAnimEntry(crMdl)
					if not entry then
						continue
					end
					local carried = self.carried and table.find(self.carried, crMdl.Name)
					if carried and not entry.hiddenEffects then
						entry.hiddenEffects = {}
						for _, info in entry.parts do
							info.part.LocalTransparencyModifier = 1
						end
						for _, effect in crMdl:GetDescendants() do
							if
								(
									effect:IsA("BillboardGui")
									or effect:IsA("ParticleEmitter")
									or effect:IsA("Light")
									or effect:IsA("Beam")
								) and effect.Enabled
							then
								effect.Enabled = false
								table.insert(entry.hiddenEffects, effect)
							end
						end
					elseif not carried and entry.hiddenEffects then
						for _, info in entry.parts do
							info.part.LocalTransparencyModifier = 0
						end
						for _, effect in entry.hiddenEffects do
							effect.Enabled = true
						end
						entry.hiddenEffects = nil
					end
					if carried then
						continue
					end
					local rootCF = entry.rootPart.CFrame
					local dist = if refPos then (rootCF.Position - refPos).Magnitude else 0

					if reduced or dist > LOD_ANIMATION_DISTANCE then
						restoreCreatureNeutral(entry)
						continue
					end

					local bobY = math.sin(nowClock * 2.2 + entry.phase) * 0.055 * entry.scale
					local reactHopY = 0
					local cid = tostring(crMdl:GetAttribute("CreatureId") or crMdl.Name)
					local reactStart = self.creatureReacts[cid]
					if reactStart then
						local elapsed = nowClock - reactStart
						if elapsed >= 0 and elapsed <= 0.48 then
							reactHopY = math.sin((elapsed / 0.48) * math.pi) * 0.65 * math.min(entry.scale, 1.2)
						elseif elapsed > 0.48 then
							self.creatureReacts[cid] = nil
						end
					end
					local totalLiftY = bobY + reactHopY

					local eyeSquashY = 1
					if nowClock >= entry.nextBlinkAt then
						entry.blinkEndAt = nowClock + 0.13
						entry.nextBlinkAt = nowClock + 3.0 + ((entry.phase * 1.7 + nowClock) % 2.1)
					end
					if nowClock <= entry.blinkEndAt then
						eyeSquashY = 0.15
					end

					local targetYaw = 0
					local gazeWorld: Vector3? = nil
					if incubatingEggPos and (incubatingEggPos - rootCF.Position).Magnitude <= 20 then
						gazeWorld = incubatingEggPos
					elseif playerPos and (playerPos - rootCF.Position).Magnitude <= GAZE_PLAYER_DISTANCE then
						gazeWorld = playerPos
					end

					if gazeWorld then
						local localDir = rootCF:PointToObjectSpace(gazeWorld)
						if localDir.Z < -0.25 then
							local rawYaw = math.atan2(-localDir.X, -localDir.Z)
							targetYaw = math.clamp(rawYaw, -MAX_GAZE_YAW, MAX_GAZE_YAW)
						end
					end
					local blend = math.min(1, dt * 6.5)
					entry.currentYaw += (targetYaw - entry.currentYaw) * blend

					local headPivot = entry.headRelPos
					local headTurnCF = CFrame.new(headPivot) * CFrame.Angles(0, entry.currentYaw, 0) * CFrame.new(-headPivot)
					local bodyShift = Vector3.new(0, totalLiftY, 0)
					local tilt = math.sin(nowClock * 1.65 + entry.phase) * 0.035
					local pose = rootCF * CFrame.new(bodyShift) * CFrame.Angles(0, entry.currentYaw, tilt)
					if entry.bones then
						PetMotion.pose(
							entry.bones,
							entry.species,
							nowClock,
							entry.phase,
							entry.height,
							entry.currentYaw,
							reactHopY / entry.scale
						)
						pose = rootCF
					end
					local crest, chest = pose, pose
					if entry.bones and entry.species == "pinflamme" then
						local neck = entry.bones[3]
						crest = neck.TransformedWorldCFrame * neck.WorldCFrame:Inverse() * rootCF
					elseif entry.bones and entry.species == "lumelle" then
						local body = entry.bones[2]
						chest = body.TransformedWorldCFrame * body.WorldCFrame:Inverse() * rootCF
					end
					local pivot = entry.orbitPivot
					local orbit = if pivot
						then pose * pivot * CFrame.Angles(0, nowClock * 1.6, 0) * pivot:Inverse()
						else pose

					for _, pInfo in ipairs(entry.parts) do
						if pInfo.part.Parent then
							if pInfo.group == "companion" then
								if not entry.bones then
									pInfo.part.CFrame = pose * pInfo.relCF
								end
							elseif pInfo.group == "crest" then
								pInfo.part.CFrame = crest * pInfo.relCF
								if pInfo.part.Name == "EmberCore" then
									pInfo.part.Size = pInfo.baseSize * (1 + 0.1 * math.sin(nowClock * 8 + entry.phase))
								end
							elseif pInfo.group == "pearl" then
								pInfo.part.CFrame = chest * pInfo.relCF
								pInfo.part.Size = pInfo.baseSize * (1 + 0.08 * math.sin(nowClock * 3.1 + entry.phase))
							elseif pInfo.group == "void" then
								local wave = math.sin(nowClock * 2.25 + pInfo.relCF.X * 2)
								pInfo.part.CFrame = rootCF
									* CFrame.new(0, wave * entry.height * 0.035, 0)
									* pInfo.relCF
									* CFrame.Angles(0, nowClock * 1.9, 0)
							elseif pInfo.group == "orbit" then
								pInfo.part.CFrame = orbit * pInfo.relCF
							elseif pInfo.group == "grounded" then
								if reactHopY > 0.001 then
									pInfo.part.CFrame = rootCF * (CFrame.new(0, reactHopY, 0) * pInfo.relCF)
								else
									pInfo.part.CFrame = rootCF * pInfo.relCF
								end
							elseif pInfo.group == "head" or pInfo.group == "eye" then
								pInfo.part.CFrame = rootCF * (CFrame.new(bodyShift) * headTurnCF * pInfo.relCF)
								if pInfo.group == "eye" then
									pInfo.part.Size =
										Vector3.new(pInfo.baseSize.X, pInfo.baseSize.Y * eyeSquashY, pInfo.baseSize.Z)
								end
							else
								pInfo.part.CFrame = rootCF * (CFrame.new(bodyShift) * pInfo.relCF)
							end
						end
					end
					entry.isNeutral = false
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Reactions visuelles (toucher, naissance, admiration)
----------------------------------------------------------------------

function WorldFXController:_emitBurstAt(pos: Vector3, colorA: Color3, colorB: Color3, count: number)
	if self.reducedMotion then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Size = Vector3.new(0.8, 0.8, 0.8)
	anchor.Position = pos
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Parent = self.fxRoot

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(colorA, colorB)
	pe.Size = NumberSequence.new(0.38, 0)
	pe.Lifetime = NumberRange.new(0.65, 1.15)
	pe.Speed = NumberRange.new(3.5, 7.0)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.95
	pe.Rate = 0
	pe.Parent = anchor
	pe:Emit(count)

	task.delay(1.4, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

function WorldFXController:playCreatureReact(creatureId: string)
	if type(creatureId) ~= "string" or #creatureId == 0 then
		return
	end
	if self.reducedMotion then
		return
	end
	self.creatureReacts[creatureId] = os.clock()
	local mdl = self:_findCreatureModelById(creatureId)
	if mdl and mdl.PrimaryPart then
		self:_emitBurstAt(mdl.PrimaryPart.Position + Vector3.new(0, 2.2, 0), hex("#FDE68A"), hex("#A3E65E"), 8)
	end
end

function WorldFXController:playHatchCelebration(plotIndex: number,slot:number?)
	if self.reducedMotion then
		return
	end
	local pf = self:_getPlotFolder(plotIndex)
	if not pf then
		return
	end
	local inc = pf:FindFirstChild("Slot_" .. tostring(slot or 1), true)
	if inc and inc:IsA("BasePart") then
		self:_emitBurstAt(inc.Position + Vector3.new(0, 2.4, 0), hex("#FFE14D"), hex("#68C76E"), 14)
	end
	local placed = pf:FindFirstChild("PlacedCreatures")
	if placed then
		local now = os.clock()
		local idx = 0
		for _, mdl in ipairs(placed:GetChildren()) do
			if mdl:IsA("Model") then
				local cid = tostring(mdl:GetAttribute("CreatureId") or mdl.Name)
				self.creatureReacts[cid] = now + idx * 0.06
				idx += 1
			end
		end
	end
end

function WorldFXController:playAdmireSparkles(creatureId: string?, plotIndex: number?)
	local targetPos: Vector3? = nil
	if plotIndex then
		local pf = self:_getPlotFolder(plotIndex)
		if pf then
			local placed = pf:FindFirstChild("PlacedCreatures")
			if placed and creatureId then
				local mdl = placed:FindFirstChild(creatureId)
				if mdl and mdl:IsA("Model") and mdl.PrimaryPart then
					targetPos = mdl.PrimaryPart.Position + Vector3.new(0, 2.5, 0)
					self:playCreatureReact(creatureId)
				end
			end
			if not targetPos then
				local inc = pf:FindFirstChild("Slot_1", true)
				if inc and inc:IsA("BasePart") then
					targetPos = inc.Position + Vector3.new(0, 3, 0)
				end
			end
		end
	end
	if not targetPos then
		return
	end
	self:_emitBurstAt(targetPos, hex("#FDE68A"), hex("#FF8CE0"), 14)
end

----------------------------------------------------------------------
-- API publique d'etat & meteo
----------------------------------------------------------------------

function WorldFXController:applyState(state: { [string]: any })
	self.lastState = state

	if type(state.serverTime) == "number" then
		self.serverTimeBase = state.serverTime
		self.serverTimeClock = os.clock()
	end

	-- En visite chez un voisin, libere immediatement tout cadrage d'arrivee
	if state.isVisitingNeighbor and (self.arrivalCamActive or self.arrivalPending) then
		self:_releaseArrivalCamera()
	end

	local profile = state.profile
	if profile then
		local settings = profile.settings or {}
		self.reducedMotion = settings.reducedMotion == true
		self.tutorialStep = (profile.tutorial and profile.tutorial.step) or 3
		self.firstFusionDone = (profile.tutorial and profile.tutorial.firstFusionDone == true) or false
	end

	if type(state.guidance) == "table" then
		self.hasGuidanceField = true
		local key = state.guidance.targetWorldKey
		self.guidanceTargetWorldKey = if type(key) == "string" and #key > 0 then key else nil
	else
		self.hasGuidanceField = false
		self.guidanceTargetWorldKey = nil
	end

	if state.plotIndex ~= nil then
		local newPlotIdx = tonumber(state.plotIndex)
		self.myPlotIndex = newPlotIdx
		if newPlotIdx and not self.initialCameraFocused then
			self.initialCameraFocused = true
			if self.tutorialStep < 2 and not state.isVisitingNeighbor then
				self:focusPlotArrival()
			end
		end
	end

	local effW = tostring(state.effectiveWeather or state.weather or "clear")
	self:setWeather(effW)

	if state.plotArcState and state.plotArcState.plotId then
		self:onArcState(state.plotArcState)
	end
end

function WorldFXController:setWeather(weatherId: string)
	local id = if WEATHER_LIGHTING[weatherId] then weatherId else "clear"
	local cfg = WEATHER_LIGHTING[id]

	if self.currentWeather ~= id then
		self.currentWeather = id
		if self.reducedMotion then
			Lighting.Ambient = cfg.ambient
			Lighting.Brightness = cfg.brightness
			Lighting.ClockTime = cfg.clockTime
		else
			TweenService:Create(Lighting, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Ambient = cfg.ambient,
				Brightness = cfg.brightness,
				ClockTime = cfg.clockTime,
			}):Play()
		end
	end

	local w = self:_findWorld()
	if w then
		local plaza = w:FindFirstChild("CentralPlaza")
		local stele = if plaza then plaza:FindFirstChild("WeatherStele") else nil
		local orb = if stele then stele:FindFirstChild("WeatherOrb") else nil
		if orb and orb:IsA("BasePart") then
			orb.Color = cfg.orbColor
		end
		if self.myPlotIndex then
			local pf = self:_getPlotFolder(self.myPlotIndex)
			local tower = if pf then pf:FindFirstChild("WeatherBeaconTower") else nil
			local bOrb = if tower then tower:FindFirstChild("WeatherBeaconOrb") else nil
			if bOrb and bOrb:IsA("BasePart") then
				bOrb.Color = cfg.orbColor
			end
		end
	end

	if self.blizzardEmitter and self.stormEmitter then
		self.blizzardEmitter.Enabled = (not self.reducedMotion) and (id == "blizzard" or id == "boreal")
		self.stormEmitter.Enabled = (not self.reducedMotion) and (id == "storm" or id == "boreal")
	end
end

function WorldFXController:onArcState(arcPayload: { [string]: any })
	local plotId = tonumber(arcPayload.plotId)
	if not plotId then
		return
	end
	self.arcStates[plotId] = arcPayload
	self:_rebuildArcVisual(plotId)
end

----------------------------------------------------------------------
-- Boucle RenderStepped legere (camera arrivee, meteo, guide, arcs, creatures & oeufs, gains)
----------------------------------------------------------------------

function WorldFXController:_startUpdateLoop()
	local accumArcCheck = 0
	RunService.RenderStepped:Connect(function(dt)
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil

		if self.companions and hrp then
			for i, model in self.companions:GetChildren() do
				local y = if self.reducedMotion then -1.05 else -1.05 + 0.13 * math.sin(3 * os.clock() + i)
				model:PivotTo(
					hrp.CFrame * CFrame.new(if i == 1 then -2.65 else 2.65, y, 0.65) * CFrame.Angles(0, math.pi, 0)
				)
			end
		end

		-- 0. Maintien doux de la camera d'arrivee jusqu'au premier mouvement du personnage
		if self.arrivalPending and hrp and hum then
			self:_tryFrameNest()
		end
		if self.arrivalCamActive then
			if hum and hum.MoveDirection.Magnitude > 0.05 then
				self:_releaseArrivalCamera()
			else
				local camera = Workspace.CurrentCamera
				if camera and self.arrivalCamCFrame then
					if camera.CameraType ~= Enum.CameraType.Scriptable then
						camera.CameraType = Enum.CameraType.Scriptable
					end
					camera.CFrame = self.arrivalCamCFrame
				end
			end
		end

		local refPos: Vector3? = nil
		if Workspace.CurrentCamera then
			refPos = Workspace.CurrentCamera.CFrame.Position
		elseif hrp and hrp:IsA("BasePart") then
			refPos = hrp.Position
		end

		if refPos then
			self.animateGarden(os.clock(), refPos, self.reducedMotion)
		end

		-- 1. Suit le joueur pour l'ancre meteo legere
		if self.weatherPart and hrp and hrp:IsA("BasePart") then
			self.weatherPart.Position = hrp.Position + Vector3.new(0, 22, 0)
		end

		-- 2. Met a jour la piste lumineuse discrete
		local targetPos = if self.arrivalCamActive then nil else self:_getGuideTargetPosition()
		if targetPos and hrp and hrp:IsA("BasePart") and self.guideStartPart and self.guideEndPart and self.guideBeam then
			self.guideStartPart.Position = hrp.Position - Vector3.new(0, 2.2, 0)
			self.guideEndPart.Position = targetPos
			self.guideBeam.Enabled = true
		elseif self.guideBeam then
			self.guideBeam.Enabled = false
		end

		-- 3. Creatures vivantes & oeufs animes (LOD > 36 studs = pause)
		local nowClock = os.clock()
		self:_updateLivingWorld(dt, nowClock, refPos)

		-- 4. Gains locaux discrets a la source (max 1 toutes les 2.2 s, 0 en reducedMotion)
		self:_tickLocalCoinPopups(nowClock, refPos)

		-- 5. Animation douce (non stroboscopique) des arcs actifs + reconnexion si PlotService a recree les modeles
		accumArcCheck += dt
		for plotId, arcState in pairs(self.arcStates) do
			if arcState.active == true then
				local cont = self.arcContainers[plotId]
				local core = if cont then cont:FindFirstChild("ArcCoreBeam") :: Beam? else nil
				local needsRebuild = (cont == nil)
					or (core == nil)
					or (core.Attachment0 == nil)
					or (core.Attachment1 == nil)
					or (not core.Attachment0:IsDescendantOf(Workspace))
					or (not core.Attachment1:IsDescendantOf(Workspace))

				if needsRebuild and accumArcCheck >= 0.4 then
					self:_rebuildArcVisual(plotId)
				elseif core and not self.reducedMotion then
					local sway = math.sin(nowClock * 5.0 + plotId) * 0.52
					core.CurveSize0 = 1.5 + sway
					core.CurveSize1 = -1.5 + sway
				end
			end
		end
		if accumArcCheck >= 0.4 then
			accumArcCheck = 0
		end
	end)
end

return WorldFXController
