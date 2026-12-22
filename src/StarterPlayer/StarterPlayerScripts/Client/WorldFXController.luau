--!strict
--[[
	WorldFXController.luau
	Effets visuels locaux du monde 3D (client-only, mobile-safe, respecte reducedMotion) :
	- Piste lumineuse discrète au sol guidant le tutoriel (Œuf 1 -> Œuf 2 -> Laboratoire), coupée après 1re fusion
	- Moment signature Arc Conducteur (RE_ArcState) : double Beam entre cornes des 2 conducteurs,
	  anneau de zone d'effet au sol (rayon 12 studs) et étiquette flottante "Arc Conducteur actif ! Électrique : 5 % -> 50 %"
	- Ambiance météo légère (clear / storm / blizzard / boreal) + effet festif local "Admirer ✨"
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))

local LocalPlayer = Players.LocalPlayer

local WorldFXController = {}
WorldFXController.__index = WorldFXController

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local WEATHER_LIGHTING: { [string]: { ambient: Color3, brightness: number, clockTime: number, orbColor: Color3 } } = {
	clear = {
		ambient = Color3.fromRGB(115, 122, 140),
		brightness = 2.2,
		clockTime = 13.5,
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

function WorldFXController.new()
	local self = setmetatable({}, WorldFXController)
	self.reducedMotion = false
	self.currentWeather = "clear"
	self.myPlotIndex = nil :: number?
	self.tutorialStep = 0
	self.firstFusionDone = false
	self.arcStates = {} :: { [number]: { [string]: any } }
	self.arcContainers = {} :: { [number]: Folder }
	self.guideFolder = nil :: Folder?
	self.guideBeam = nil :: Beam?
	self.guideStartPart = nil :: Part?
	self.guideEndPart = nil :: Part?
	self.weatherPart = nil :: Part?

	local fxRoot = Workspace:FindFirstChild("MixAMonsterClientFX")
	if fxRoot then
		fxRoot:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "MixAMonsterClientFX"
	root.Parent = Workspace
	self.fxRoot = root

	self:_initTutorialGuide()
	self:_initWeatherEmitter()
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
	beam.Width0 = 0.7
	beam.Width1 = 0.9
	beam.LightEmission = 0.85
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 0.35),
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

function WorldFXController:_getGuideTargetPosition(): Vector3?
	if self.firstFusionDone or self.tutorialStep >= 3 then
		return nil
	end
	local w = self:_findWorld()
	if not w then
		return nil
	end
	if self.tutorialStep == 0 or self.tutorialStep == 1 then
		if self.myPlotIndex then
			local pf = self:_getPlotFolder(self.myPlotIndex)
			local inc = if pf then pf:FindFirstChild("Incubator_1") else nil
			if inc and inc:IsA("BasePart") then
				return inc.Position + Vector3.new(0, 0.9, 0)
			end
		end
	elseif self.tutorialStep == 2 then
		local plaza = w:FindFirstChild("CentralPlaza")
		local lab = if plaza then plaza:FindFirstChild("FusionLab") else nil
		local console = if lab then lab:FindFirstChild("LabConsole") else nil
		if console and console:IsA("BasePart") then
			return console.Position + Vector3.new(0, 0.5, 0)
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Moment Signature : Arc Conducteur (RE_ArcState)
----------------------------------------------------------------------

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

	local container = Instance.new("Folder")
	container.Name = "ConductiveArc_Plot_" .. tostring(plotId)
	container:SetAttribute("CreatureAId", tostring(arcState.creatureAId))
	container:SetAttribute("CreatureBId", tostring(arcState.creatureBId))
	container.Parent = self.fxRoot
	self.arcContainers[plotId] = container

	local reduced = self.reducedMotion

	-- 1. Double Beam électrique (cœur blanc pur + halo cyan/jaune) reliant les cornes
	local beamCore = Instance.new("Beam")
	beamCore.Name = "ArcCoreBeam"
	beamCore.Attachment0 = attA
	beamCore.Attachment1 = attB
	beamCore.Color = ColorSequence.new(Color3.new(1, 1, 1), hex("#FFE14D"))
	beamCore.Width0 = 0.28
	beamCore.Width1 = 0.28
	beamCore.CurveSize0 = 1.6
	beamCore.CurveSize1 = -1.6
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
	beamHalo.Width0 = 0.95
	beamHalo.Width1 = 0.95
	beamHalo.CurveSize0 = 1.8
	beamHalo.CurveSize1 = -1.8
	beamHalo.FaceCamera = true
	beamHalo.LightEmission = 0.9
	beamHalo.Transparency = NumberSequence.new(0.45)
	beamHalo.Segments = 14
	beamHalo.Parent = container

	-- Point milieu de l'arc
	local posA = attA.WorldPosition
	local posB = attB.WorldPosition
	local midPos = (posA + posB) * 0.5
	local groundY = 0.14
	local plotGround = pf:FindFirstChild("PlotGround")
	if plotGround and plotGround:IsA("BasePart") then
		groundY = plotGround.Position.Y + plotGround.Size.Y * 0.5 + 0.14
	end
	local midGround = Vector3.new(midPos.X, groundY, midPos.Z)

	local midAnchor = Instance.new("Part")
	midAnchor.Name = "ArcMidAnchor"
	midAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
	midAnchor.Position = midPos + Vector3.new(0, 0.6, 0)
	midAnchor.Transparency = 1
	midAnchor.Anchored = true
	midAnchor.CanCollide = false
	midAnchor.CanQuery = false
	midAnchor.Parent = container
	local midAtt = Instance.new("Attachment")
	midAtt.Parent = midAnchor

	-- 2. Anneau de zone d'effet au sol (rayon = 12 studs autour du milieu)
	local radius = GameConfig.ARC_INCUBATOR_RADIUS or 12
	local segCount = 16
	local segLen = (2 * math.pi * radius) / segCount * 0.9
	for i = 0, segCount - 1 do
		local a = (i / segCount) * math.pi * 2
		local p = midGround + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local seg = Instance.new("Part")
		seg.Name = "ArcZoneRing_" .. tostring(i)
		seg.Size = Vector3.new(0.28, 0.14, segLen)
		seg.CFrame = CFrame.new(p) * CFrame.Angles(0, -a, 0)
		seg.Color = if i % 2 == 0 then hex("#3AD6FF") else hex("#FFE14D")
		seg.Material = Enum.Material.Neon
		seg.Transparency = if reduced then 0.42 else 0.25
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CastShadow = false
		seg.Parent = container
	end

	-- 3. Filament secondaire vers la couveuse si elle est dans la zone
	if arcState.incubatorInZone == true then
		local inc = pf:FindFirstChild("Incubator_1")
		if inc and inc:IsA("BasePart") then
			local incAtt = inc:FindFirstChild("IncubatorCenterAttachment")
			if incAtt and incAtt:IsA("Attachment") then
				local feedBeam = Instance.new("Beam")
				feedBeam.Name = "ArcIncubatorFeed"
				feedBeam.Attachment0 = midAtt
				feedBeam.Attachment1 = incAtt
				feedBeam.Color = ColorSequence.new(hex("#FFE14D"), hex("#3AD6FF"))
				feedBeam.Width0 = 0.24
				feedBeam.Width1 = 0.42
				feedBeam.FaceCamera = true
				feedBeam.LightEmission = 1
				feedBeam.Transparency = NumberSequence.new(0.18)
				feedBeam.Parent = container
			end
		end
	end

	-- 4. Étiquette flottante lisible expliquant le bonus exact
	local bb = Instance.new("BillboardGui")
	bb.Name = "ArcBanner"
	bb.Adornee = midAnchor
	bb.Size = UDim2.fromOffset(250, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	bb.MaxDistance = 85
	bb.LightInfluence = 0
	bb.Parent = midAnchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 26, 46)
	lbl.BackgroundTransparency = 0.12
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = if arcState.incubatorInZone == true
		then "⚡ Arc Conducteur actif !\nÉlectrique : 5 % → 50 %"
		else "⚡ Arc Conducteur actif !\nApprochez la couveuse (≤ 12 studs)"
	lbl.TextColor3 = hex("#FFE14D")
	lbl.TextScaled = true
	lbl.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 9)
	c.Parent = lbl
	local st = Instance.new("UIStroke")
	st.Color = hex("#3AD6FF")
	st.Thickness = 1.6
	st.Parent = lbl
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 10
	tc.MaxTextSize = 14
	tc.Parent = lbl
end

----------------------------------------------------------------------
-- API publique
----------------------------------------------------------------------

function WorldFXController:applyState(state: { [string]: any })
	local profile = state.profile
	if profile then
		local settings = profile.settings or {}
		self.reducedMotion = settings.reducedMotion == true
		self.tutorialStep = (profile.tutorial and profile.tutorial.step) or 3
		self.firstFusionDone = (profile.tutorial and profile.tutorial.firstFusionDone == true) or false
	end

	if state.plotIndex ~= nil then
		self.myPlotIndex = tonumber(state.plotIndex)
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

	-- Met à jour l'orbe de la Stèle Météo si présent
	local w = self:_findWorld()
	if w then
		local plaza = w:FindFirstChild("CentralPlaza")
		local stele = if plaza then plaza:FindFirstChild("WeatherStele") else nil
		local orb = if stele then stele:FindFirstChild("WeatherOrb") else nil
		if orb and orb:IsA("BasePart") then
			orb.Color = cfg.orbColor
		end
	end

	-- Particules météo légères (désactivées si reducedMotion)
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
				end
			end
			if not targetPos then
				local inc = pf:FindFirstChild("Incubator_1")
				if inc and inc:IsA("BasePart") then
					targetPos = inc.Position + Vector3.new(0, 3, 0)
				end
			end
		end
	end
	if not targetPos then
		return
	end

	local anchor = Instance.new("Part")
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = targetPos
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Parent = self.fxRoot

	if not self.reducedMotion then
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(hex("#FDE68A"), hex("#FF8CE0"))
		pe.Size = NumberSequence.new(0.45, 0)
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Speed = NumberRange.new(4, 8)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 1
		pe.Rate = 0
		pe.Parent = anchor
		pe:Emit(14)
	end

	task.delay(1.8, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

function WorldFXController:_startUpdateLoop()
	local accumArcCheck = 0
	RunService.RenderStepped:Connect(function(dt)
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil

		-- 1. Suit le joueur pour l'ancre météo légère
		if self.weatherPart and hrp and hrp:IsA("BasePart") then
			self.weatherPart.Position = hrp.Position + Vector3.new(0, 22, 0)
		end

		-- 2. Met à jour la piste lumineuse tutorielle
		local targetPos = self:_getGuideTargetPosition()
		if targetPos and hrp and hrp:IsA("BasePart") and self.guideStartPart and self.guideEndPart and self.guideBeam then
			self.guideStartPart.Position = hrp.Position - Vector3.new(0, 2.2, 0)
			self.guideEndPart.Position = targetPos
			self.guideBeam.Enabled = true
		elseif self.guideBeam then
			self.guideBeam.Enabled = false
		end

		-- 3. Animation douce (non stroboscopique) des arcs actifs + reconnexion si PlotService a recréé les modèles
		accumArcCheck += dt
		local t = os.clock()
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
					-- Ondulation organique douce (aucun flash stroboscopique)
					local sway = math.sin(t * 5.0 + plotId) * 0.55
					core.CurveSize0 = 1.6 + sway
					core.CurveSize1 = -1.6 + sway
				end
			end
		end
		if accumArcCheck >= 0.4 then
			accumArcCheck = 0
		end
	end)
end

return WorldFXController
