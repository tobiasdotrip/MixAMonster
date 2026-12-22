--!strict
--[[
	LabUI.luau
	Écran Laboratoire de Fusion : sélection Parent A / Parent B (protection favoris locked),
	prévisualisation exacte calculée par le serveur (RF_PreviewFusion), silhouettes inconnues,
	stabilisateur post-Dc, confirmation explicite avant consommation (RF_FuseCreatures),
	et écran de révélation (respectant fastReveal & reducedMotion) avec actions immédiates.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))

local LabUI = {}
LabUI.__index = LabUI

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local function addCorner(inst: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function addStroke(inst: Instance, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.Parent = inst
	return s
end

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

local function formatPct(entry: { [string]: any }): string
	local pct = tonumber(entry.pct)
	if pct == nil and entry.weightBps ~= nil then
		pct = (tonumber(entry.weightBps) or 0) / 100
	elseif pct == nil and entry.probBps ~= nil then
		pct = (tonumber(entry.probBps) or 0) / 100
	elseif pct == nil and entry.probability ~= nil then
		pct = (tonumber(entry.probability) or 0) * 100
	end
	pct = pct or 0
	if math.abs(pct - math.floor(pct)) < 0.05 then
		return string.format("%d %%", math.floor(pct + 0.5))
	end
	return string.format("%.1f %%", pct)
end

local function sourceLabelFr(src: string?): string
	if src == "stabilized" then
		return "Stabilisé"
	elseif src == "inherit_both" then
		return "2 parents"
	elseif src == "inherit_one" then
		return "1 parent"
	end
	return "Spontané"
end

function LabUI.new(screenGui: ScreenGui, callbacks: {
	onPreviewFusion: (idA: string, idB: string, stabilizedTrait: string?) -> { [string]: any }?,
	onFuseCreatures: (idA: string, idB: string, stabilizedTrait: string?) -> { [string]: any }?,
	onToggleLock: (creatureId: string) -> (),
	onPlaceCreature: (creatureId: string) -> (),
	onToast: (msg: string, color: Color3?) -> (),
	onClosed: () -> (),
})
	local self = setmetatable({}, LabUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any
	self.parentIdA = nil :: string?
	self.parentIdB = nil :: string?
	self.stabilizedTrait = nil :: string?
	self.currentPreview = nil :: any
	self.confirmStep = false
	self.busy = false
	self.previewSeq = 0
	self.lastResultCreature = nil :: any

	self:_buildWindow()
	return self
end

function LabUI:_buildWindow()
	local overlay = Instance.new("Frame")
	overlay.Name = "LabModalOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.45
	overlay.Visible = false
	overlay.ZIndex = 20
	overlay.Parent = self.gui

	local win = Instance.new("Frame")
	win.Name = "LabWindow"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.94, 0, 0.86, 0)
	win.BackgroundColor3 = hex("#141B2D")
	win.BorderSizePixel = 0
	win.ZIndex = 21
	win.Parent = overlay
	addCorner(win, 14)
	addStroke(win, hex("#3AD6FF"), 2, 0.2)

	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(300, 290)
	sc.MaxSize = Vector2.new(860, 620)
	sc.Parent = win

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 48)
	header.BackgroundColor3 = hex("#1E293B")
	header.BorderSizePixel = 0
	header.ZIndex = 22
	header.Parent = win
	addCorner(header, 14)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -56, 1, 0)
	title.Position = UDim2.new(0, 14, 0, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = "🧪 Laboratoire de Fusion"
	title.TextColor3 = hex("#F8FAFC")
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 23
	title.Parent = header
	local tCons = Instance.new("UITextSizeConstraint")
	tCons.MinTextSize = 14
	tCons.MaxTextSize = 20
	tCons.Parent = title

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(38, 38)
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
	closeBtn.BackgroundColor3 = hex("#334155")
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 18
	closeBtn.ZIndex = 23
	closeBtn.Parent = header
	addCorner(closeBtn, 9)
	closeBtn.MouseButton1Click:Connect(function()
		self:close()
	end)

	-- Corps scrollable unique (zéro chevauchement sur mobile portrait 360x640 ou paysage 640x360)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "LabBody"
	scroll.Position = UDim2.new(0, 0, 0, 52)
	scroll.Size = UDim2.new(1, 0, 1, -56)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = hex("#3AD6FF")
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ZIndex = 22
	scroll.Parent = win

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 16)
	pad.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 10)
	listLayout.Parent = scroll

	-- 1. Slots Parent A & Parent B
	local slotsRow = Instance.new("Frame")
	slotsRow.Name = "ParentSlotsRow"
	slotsRow.Size = UDim2.new(1, 0, 0, 74)
	slotsRow.BackgroundTransparency = 1
	slotsRow.LayoutOrder = 1
	slotsRow.ZIndex = 23
	slotsRow.Parent = scroll

	local slotsLayout = Instance.new("UIListLayout")
	slotsLayout.FillDirection = Enum.FillDirection.Horizontal
	slotsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotsLayout.Padding = UDim.new(0, 8)
	slotsLayout.Parent = slotsRow

	local slotA = Instance.new("TextButton")
	slotA.Name = "SlotA"
	slotA.Size = UDim2.new(0.5, -4, 1, 0)
	slotA.BackgroundColor3 = hex("#1E293B")
	slotA.Font = Enum.Font.GothamBold
	slotA.Text = "Parent A\n(Choisir ci-dessous)"
	slotA.TextColor3 = hex("#7DD3FC")
	slotA.TextSize = 13
	slotA.TextWrapped = true
	slotA.ZIndex = 24
	slotA.Parent = slotsRow
	addCorner(slotA, 10)
	addStroke(slotA, hex("#3AD6FF"), 1.6, 0.25)
	slotA.MouseButton1Click:Connect(function()
		if self.parentIdA then
			self.parentIdA = nil
			self.stabilizedTrait = nil
			self.confirmStep = false
			self.currentPreview = nil
			self:_refreshAll()
		end
	end)

	local slotB = Instance.new("TextButton")
	slotB.Name = "SlotB"
	slotB.Size = UDim2.new(0.5, -4, 1, 0)
	slotB.BackgroundColor3 = hex("#1E293B")
	slotB.Font = Enum.Font.GothamBold
	slotB.Text = "Parent B\n(Choisir ci-dessous)"
	slotB.TextColor3 = hex("#FDE68A")
	slotB.TextSize = 13
	slotB.TextWrapped = true
	slotB.ZIndex = 24
	slotB.Parent = slotsRow
	addCorner(slotB, 10)
	addStroke(slotB, hex("#FFAA33"), 1.6, 0.25)
	slotB.MouseButton1Click:Connect(function()
		if self.parentIdB then
			self.parentIdB = nil
			self.stabilizedTrait = nil
			self.confirmStep = false
			self.currentPreview = nil
			self:_refreshAll()
		end
	end)

	-- 2. Section Prévisualisation serveur (Auto-size Y)
	local previewCard = Instance.new("Frame")
	previewCard.Name = "PreviewCard"
	previewCard.Size = UDim2.new(1, 0, 0, 0)
	previewCard.AutomaticSize = Enum.AutomaticSize.Y
	previewCard.BackgroundColor3 = hex("#1B253A")
	previewCard.LayoutOrder = 2
	previewCard.ZIndex = 23
	previewCard.Parent = scroll
	addCorner(previewCard, 12)
	addStroke(previewCard, hex("#334155"), 1.4, 0.2)

	local pPad = Instance.new("UIPadding")
	pPad.PaddingLeft = UDim.new(0, 12)
	pPad.PaddingRight = UDim.new(0, 12)
	pPad.PaddingTop = UDim.new(0, 10)
	pPad.PaddingBottom = UDim.new(0, 12)
	pPad.Parent = previewCard

	local pLayout = Instance.new("UIListLayout")
	pLayout.FillDirection = Enum.FillDirection.Vertical
	pLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pLayout.Padding = UDim.new(0, 8)
	pLayout.Parent = previewCard

	-- 3. Liste des créatures possédées
	local pickerTitle = Instance.new("TextLabel")
	pickerTitle.Name = "PickerTitle"
	pickerTitle.Size = UDim2.new(1, 0, 0, 24)
	pickerTitle.BackgroundTransparency = 1
	pickerTitle.Font = Enum.Font.GothamBold
	pickerTitle.Text = "Choisissez 2 créatures (les favoris 🔒 sont protégés) :"
	pickerTitle.TextColor3 = hex("#CBD5E1")
	pickerTitle.TextSize = 13
	pickerTitle.TextXAlignment = Enum.TextXAlignment.Left
	pickerTitle.LayoutOrder = 3
	pickerTitle.ZIndex = 23
	pickerTitle.Parent = scroll

	local pickerGrid = Instance.new("Frame")
	pickerGrid.Name = "PickerGrid"
	pickerGrid.Size = UDim2.new(1, 0, 0, 0)
	pickerGrid.AutomaticSize = Enum.AutomaticSize.Y
	pickerGrid.BackgroundTransparency = 1
	pickerGrid.LayoutOrder = 4
	pickerGrid.ZIndex = 23
	pickerGrid.Parent = scroll

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 72)
	gridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = pickerGrid

	-- Panneau de résultat de fusion (superposé dans la fenêtre Lab)
	local resultPanel = Instance.new("Frame")
	resultPanel.Name = "FusionResultPanel"
	resultPanel.Size = UDim2.new(1, -24, 1, -68)
	resultPanel.Position = UDim2.new(0, 12, 0, 56)
	resultPanel.BackgroundColor3 = hex("#0F172A")
	resultPanel.Visible = false
	resultPanel.ZIndex = 30
	resultPanel.Parent = win
	addCorner(resultPanel, 12)
	addStroke(resultPanel, hex("#F5C542"), 2, 0.1)

	local rScroll = Instance.new("ScrollingFrame")
	rScroll.Size = UDim2.fromScale(1, 1)
	rScroll.BackgroundTransparency = 1
	rScroll.BorderSizePixel = 0
	rScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	rScroll.ScrollBarThickness = 5
	rScroll.ZIndex = 31
	rScroll.Parent = resultPanel

	local rPad = Instance.new("UIPadding")
	rPad.PaddingLeft = UDim.new(0, 16)
	rPad.PaddingRight = UDim.new(0, 16)
	rPad.PaddingTop = UDim.new(0, 14)
	rPad.PaddingBottom = UDim.new(0, 14)
	rPad.Parent = rScroll

	local rLayout = Instance.new("UIListLayout")
	rLayout.FillDirection = Enum.FillDirection.Vertical
	rLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.Padding = UDim.new(0, 10)
	rLayout.Parent = rScroll

	self.overlay = overlay
	self.slotABtn = slotA
	self.slotBBtn = slotB
	self.previewCard = previewCard
	self.pickerGrid = pickerGrid
	self.resultPanel = resultPanel
	self.resultScroll = rScroll
end

function LabUI:isOpen(): boolean
	return self.overlay.Visible
end

function LabUI:open(state: { [string]: any })
	self.state = state
	self.confirmStep = false
	self.resultPanel.Visible = false
	self.overlay.Visible = true
	self:_validateSelection()
	self:_refreshAll()
	if self.parentIdA and self.parentIdB then
		self:_requestPreview()
	end
end

function LabUI:close()
	self.overlay.Visible = false
	self.resultPanel.Visible = false
	self.confirmStep = false
	self.callbacks.onClosed()
end

function LabUI:updateState(state: { [string]: any })
	self.state = state
	if not self.overlay.Visible then
		return
	end
	self:_validateSelection()
	self:_refreshAll()
end

function LabUI:_findCreature(id: string?): { [string]: any }?
	if not id or not self.state or not self.state.profile then
		return nil
	end
	for _, c in ipairs(self.state.profile.creatures or {}) do
		if c.id == id then
			return c
		end
	end
	return nil
end

function LabUI:_validateSelection()
	if self.parentIdA then
		local cA = self:_findCreature(self.parentIdA)
		if not cA or cA.locked == true then
			self.parentIdA = nil
			self.currentPreview = nil
		end
	end
	if self.parentIdB then
		local cB = self:_findCreature(self.parentIdB)
		if not cB or cB.locked == true or self.parentIdB == self.parentIdA then
			self.parentIdB = nil
			self.currentPreview = nil
		end
	end
end

function LabUI:_describeCreatureCompact(c: { [string]: any }): string
	local spDef = GameConfig.SPECIES[c.speciesId]
	local nameFr = if spDef then spDef.nameFr else tostring(c.speciesId)
	local szDef = GameConfig.SIZES[c.size or "Normal"]
	local szText = if c.size and c.size ~= "Normal" and szDef then (" [" .. szDef.nameFr .. "]") else ""
	local mutIcons = {}
	for _, mId in ipairs(c.mutations or {}) do
		local mDef = GameConfig.MUTATIONS[mId]
		if mDef then
			table.insert(mutIcons, mDef.icon)
		end
	end
	local mutStr = if #mutIcons > 0 then (" " .. table.concat(mutIcons, "")) else ""
	return string.format("%s G%d%s%s", nameFr, tonumber(c.generation) or 1, szText, mutStr)
end

function LabUI:_requestPreview()
	if not self.parentIdA or not self.parentIdB then
		self.currentPreview = nil
		self:_renderPreview()
		return
	end

	self.previewSeq += 1
	local seq = self.previewSeq
	local idA = self.parentIdA
	local idB = self.parentIdB
	local stab = self.stabilizedTrait

	self:_renderPreviewLoading()

	task.spawn(function()
		local resp = self.callbacks.onPreviewFusion(idA, idB, stab)
		if seq ~= self.previewSeq then
			return
		end
		if resp and resp.ok and resp.data then
			local pv = if type(resp.data.preview) == "table" then table.clone(resp.data.preview) else table.clone(resp.data)
			if resp.data.canFuse ~= nil then
				pv.canFuse = resp.data.canFuse
			end
			if resp.data.canAffordStabilization ~= nil then
				pv.canAffordStabilization = resp.data.canAffordStabilization
			end
			if resp.data.lockedParentIds ~= nil then
				pv.lockedParentIds = resp.data.lockedParentIds
			end
			if resp.data.lockWarning ~= nil then
				pv.lockWarning = resp.data.lockWarning
			end
			self.currentPreview = pv
		else
			self.currentPreview = { errorMessage = (resp and resp.code) or "Prévisualisation indisponible" }
		end
		self:_renderPreview()
	end)
end

function LabUI:_clearChildrenExceptLayout(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") and not child:IsA("UIPadding") and not child:IsA("UICorner") and not child:IsA("UIStroke") then
			child:Destroy()
		end
	end
end

function LabUI:_renderPreviewLoading()
	self:_clearChildrenExceptLayout(self.previewCard)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 32)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.Text = "Calcul exact des probabilités par le serveur..."
	lbl.TextColor3 = hex("#7DD3FC")
	lbl.TextSize = 13
	lbl.ZIndex = 24
	lbl.Parent = self.previewCard
end

function LabUI:_renderPreview()
	self:_clearChildrenExceptLayout(self.previewCard)

	local parentA = self:_findCreature(self.parentIdA)
	local parentB = self:_findCreature(self.parentIdB)
	if not parentA or not parentB then
		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, 0, 0, 44)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.GothamMedium
		hint.Text = "Sélectionnez 2 créatures ci-dessous pour afficher les probabilités exactes calculées par le serveur."
		hint.TextColor3 = hex("#94A3B8")
		hint.TextSize = 13
		hint.TextWrapped = true
		hint.ZIndex = 24
		hint.Parent = self.previewCard
		return
	end

	local preview = self.currentPreview
	if not preview then
		return
	end

	if preview.errorMessage then
		local errLbl = Instance.new("TextLabel")
		errLbl.Size = UDim2.new(1, 0, 0, 36)
		errLbl.BackgroundTransparency = 1
		errLbl.Font = Enum.Font.GothamBold
		errLbl.Text = "Impossible de prévisualiser : " .. tostring(preview.errorMessage)
		errLbl.TextColor3 = hex("#F87171")
		errLbl.TextSize = 13
		errLbl.TextWrapped = true
		errLbl.ZIndex = 24
		errLbl.Parent = self.previewCard
		return
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Avertissement si un parent est verrouille (favori)
	if preview.canFuse == false or preview.lockWarning then
		local lockBanner = Instance.new("TextLabel")
		lockBanner.Size = UDim2.new(1, 0, 0, 0)
		lockBanner.AutomaticSize = Enum.AutomaticSize.Y
		lockBanner.BackgroundColor3 = hex("#451A03")
		lockBanner.Font = Enum.Font.GothamBold
		lockBanner.Text = "🔒 " .. tostring(preview.lockWarning or "Un parent est verrouillé en favori : retirez le cadenas dans l'Inventaire pour fusionner.")
		lockBanner.TextColor3 = hex("#FCD34D")
		lockBanner.TextSize = 12
		lockBanner.TextWrapped = true
		lockBanner.LayoutOrder = nextOrder()
		lockBanner.ZIndex = 24
		lockBanner.Parent = self.previewCard
		addCorner(lockBanner, 8)
		local lPad = Instance.new("UIPadding")
		lPad.PaddingLeft = UDim.new(0, 8)
		lPad.PaddingRight = UDim.new(0, 8)
		lPad.PaddingTop = UDim.new(0, 6)
		lPad.PaddingBottom = UDim.new(0, 6)
		lPad.Parent = lockBanner
	end

	-- Avertissement clair de consommation
	local warnBanner = Instance.new("TextLabel")
	warnBanner.Size = UDim2.new(1, 0, 0, 0)
	warnBanner.AutomaticSize = Enum.AutomaticSize.Y
	warnBanner.BackgroundColor3 = hex("#3B1D1A")
	warnBanner.Font = Enum.Font.GothamSemibold
	warnBanner.Text = string.format(
		"⚠ Consommation : %s + %s seront consommés pour créer 1 créature (Génération %d). Vos espèces restent dans le Carnet.",
		self:_describeCreatureCompact(parentA),
		self:_describeCreatureCompact(parentB),
		tonumber(preview.nextGeneration) or 2
	)
	warnBanner.TextColor3 = hex("#FDBA74")
	warnBanner.TextSize = 12
	warnBanner.TextWrapped = true
	warnBanner.LayoutOrder = nextOrder()
	warnBanner.ZIndex = 24
	warnBanner.Parent = self.previewCard
	addCorner(warnBanner, 8)
	local wPad = Instance.new("UIPadding")
	wPad.PaddingLeft = UDim.new(0, 8)
	wPad.PaddingRight = UDim.new(0, 8)
	wPad.PaddingTop = UDim.new(0, 6)
	wPad.PaddingBottom = UDim.new(0, 6)
	wPad.Parent = warnBanner

	-- Badge 1re fusion garantie ou bonus météo / arc
	if preview.isFirstFusionGuaranteed == true then
		local tutoBadge = Instance.new("TextLabel")
		tutoBadge.Size = UDim2.new(1, 0, 0, 28)
		tutoBadge.BackgroundColor3 = hex("#14532D")
		tutoBadge.Font = Enum.Font.GothamBold
		tutoBadge.Text = "★ 1re fusion tutoriel : résultat hybride 100 % garanti !"
		tutoBadge.TextColor3 = hex("#86EFAC")
		tutoBadge.TextSize = 13
		tutoBadge.LayoutOrder = nextOrder()
		tutoBadge.ZIndex = 24
		tutoBadge.Parent = self.previewCard
		addCorner(tutoBadge, 8)
	end

	if preview.arcCharged == true or preview.weather == "storm" or preview.weather == "blizzard" or preview.weather == "boreal" then
		local wDef = GameConfig.WEATHER[tostring(preview.weather or "clear")] or GameConfig.WEATHER.clear
		local ctxMsg = "Météo active : " .. wDef.nameFr
		if preview.arcCharged == true then
			ctxMsg = "⚡ Arc Conducteur actif ! Bonus Électrique appliqué sur cette fusion !"
		end
		local ctxLbl = Instance.new("TextLabel")
		ctxLbl.Size = UDim2.new(1, 0, 0, 26)
		ctxLbl.BackgroundColor3 = hex("#1E3A5F")
		ctxLbl.Font = Enum.Font.GothamBold
		ctxLbl.Text = ctxMsg
		ctxLbl.TextColor3 = if preview.arcCharged == true then hex("#FFE14D") else hex(wDef.colorHex)
		ctxLbl.TextSize = 12
		ctxLbl.TextWrapped = true
		ctxLbl.LayoutOrder = nextOrder()
		ctxLbl.ZIndex = 24
		ctxLbl.Parent = self.previewCard
		addCorner(ctxLbl, 7)
	end

	-- 1. Espèces possibles (avec silhouette sombre "Espèce inconnue" si non découverte, sans masquer %)
	local spTitle = Instance.new("TextLabel")
	spTitle.Size = UDim2.new(1, 0, 0, 20)
	spTitle.BackgroundTransparency = 1
	spTitle.Font = Enum.Font.GothamBold
	spTitle.Text = "Espèces possibles (somme = 100 %) :"
	spTitle.TextColor3 = hex("#F8FAFC")
	spTitle.TextSize = 13
	spTitle.TextXAlignment = Enum.TextXAlignment.Left
	spTitle.LayoutOrder = nextOrder()
	spTitle.ZIndex = 24
	spTitle.Parent = self.previewCard

	local discovered = (self.state and self.state.profile and self.state.profile.codex and self.state.profile.codex.discoveredSpecies) or {}
	local spOutcomes = preview.speciesOutcomes or preview.species or {}
	local spWrap = Instance.new("Frame")
	spWrap.Size = UDim2.new(1, 0, 0, 0)
	spWrap.AutomaticSize = Enum.AutomaticSize.Y
	spWrap.BackgroundTransparency = 1
	spWrap.LayoutOrder = nextOrder()
	spWrap.ZIndex = 24
	spWrap.Parent = self.previewCard
	local spL = Instance.new("UIListLayout")
	spL.FillDirection = Enum.FillDirection.Vertical
	spL.Padding = UDim.new(0, 5)
	spL.Parent = spWrap

	for _, entry in ipairs(spOutcomes) do
		local isUnknown = (entry.isUnknownSilhouette == true) or (discovered[entry.speciesId] == nil)
		local spDef = GameConfig.SPECIES[entry.speciesId]
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 38)
		row.BackgroundColor3 = if isUnknown then hex("#1A1E29") else hex("#24324A")
		row.ZIndex = 25
		row.Parent = spWrap
		addCorner(row, 8)
		addStroke(row, if isUnknown then hex("#64748B") else hex(if spDef then spDef.primaryColorHex else "#3AD6FF"), 1.4, 0.25)

		-- Pastille silhouette / couleur espèce
		local iconBox = Instance.new("TextLabel")
		iconBox.Size = UDim2.fromOffset(28, 28)
		iconBox.Position = UDim2.new(0, 6, 0.5, -14)
		iconBox.BackgroundColor3 = if isUnknown then hex("#0B0E14") else hex(if spDef then spDef.primaryColorHex else "#3AD6FF")
		iconBox.Font = Enum.Font.GothamBold
		iconBox.Text = if isUnknown then "?" else (if spDef and spDef.isConductive then "⚡" else "●")
		iconBox.TextColor3 = if isUnknown then hex("#94A3B8") else hex("#0F172A")
		iconBox.TextSize = 14
		iconBox.ZIndex = 26
		iconBox.Parent = row
		addCorner(iconBox, 7)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -118, 1, 0)
		nameLbl.Position = UDim2.new(0, 42, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.Text = if isUnknown then "Espèce inconnue (Silhouette)" else (if spDef then spDef.nameFr else tostring(entry.speciesId))
		nameLbl.TextColor3 = if isUnknown then hex("#CBD5E1") else hex("#F8FAFC")
		nameLbl.TextSize = 13
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 26
		nameLbl.Parent = row

		local pctLbl = Instance.new("TextLabel")
		pctLbl.Size = UDim2.new(0, 72, 1, 0)
		pctLbl.Position = UDim2.new(1, -78, 0, 0)
		pctLbl.BackgroundTransparency = 1
		pctLbl.Font = Enum.Font.GothamBold
		pctLbl.Text = formatPct(entry)
		pctLbl.TextColor3 = hex("#FDE68A")
		pctLbl.TextSize = 14
		pctLbl.TextXAlignment = Enum.TextXAlignment.Right
		pctLbl.ZIndex = 26
		pctLbl.Parent = row
	end

	-- 2. Tailles possibles
	local szTitle = Instance.new("TextLabel")
	szTitle.Size = UDim2.new(1, 0, 0, 20)
	szTitle.BackgroundTransparency = 1
	szTitle.Font = Enum.Font.GothamBold
	szTitle.Text = "Tailles possibles (somme = 100 %) :"
	szTitle.TextColor3 = hex("#F8FAFC")
	szTitle.TextSize = 13
	szTitle.TextXAlignment = Enum.TextXAlignment.Left
	szTitle.LayoutOrder = nextOrder()
	szTitle.ZIndex = 24
	szTitle.Parent = self.previewCard

	local szRow = Instance.new("Frame")
	szRow.Size = UDim2.new(1, 0, 0, 34)
	szRow.BackgroundTransparency = 1
	szRow.LayoutOrder = nextOrder()
	szRow.ZIndex = 24
	szRow.Parent = self.previewCard
	local szL = Instance.new("UIListLayout")
	szL.FillDirection = Enum.FillDirection.Horizontal
	szL.Padding = UDim.new(0, 6)
	szL.Parent = szRow

	for _, so in ipairs(preview.sizeOutcomes or preview.sizes or {}) do
		local szDef = GameConfig.SIZES[so.sizeId]
		local pill = Instance.new("TextLabel")
		pill.Size = UDim2.new(1 / 3, -4, 1, 0)
		pill.BackgroundColor3 = hex("#24324A")
		pill.Font = Enum.Font.GothamSemibold
		pill.Text = string.format("%s : %s", if szDef then szDef.nameFr else tostring(so.sizeId), formatPct(so))
		pill.TextColor3 = if so.sizeId == "Titanic" then hex("#FBBF24") elseif so.sizeId == "Tiny" then hex("#6EE7B7") else hex("#E2E8F0")
		pill.TextScaled = true
		pill.ZIndex = 25
		pill.Parent = szRow
		addCorner(pill, 7)
		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 9
		tc.MaxTextSize = 12
		tc.Parent = pill
	end

	-- 3. Mutations indépendantes (icône + texte + couleur)
	local mutTitle = Instance.new("TextLabel")
	mutTitle.Size = UDim2.new(1, 0, 0, 20)
	mutTitle.BackgroundTransparency = 1
	mutTitle.Font = Enum.Font.GothamBold
	mutTitle.Text = "Mutations cumulables (5 tirages indépendants) :"
	mutTitle.TextColor3 = hex("#F8FAFC")
	mutTitle.TextSize = 13
	mutTitle.TextXAlignment = Enum.TextXAlignment.Left
	mutTitle.LayoutOrder = nextOrder()
	mutTitle.ZIndex = 24
	mutTitle.Parent = self.previewCard

	local mutWrap = Instance.new("Frame")
	mutWrap.Size = UDim2.new(1, 0, 0, 0)
	mutWrap.AutomaticSize = Enum.AutomaticSize.Y
	mutWrap.BackgroundTransparency = 1
	mutWrap.LayoutOrder = nextOrder()
	mutWrap.ZIndex = 24
	mutWrap.Parent = self.previewCard
	local mutL = Instance.new("UIListLayout")
	mutL.FillDirection = Enum.FillDirection.Vertical
	mutL.Padding = UDim.new(0, 4)
	mutL.Parent = mutWrap

	for _, mo in ipairs(preview.mutationOutcomes or preview.mutations or {}) do
		local mDef = GameConfig.MUTATIONS[mo.mutationId]
		if mDef then
			local mCol = hex(mDef.colorHex)
			local mRow = Instance.new("Frame")
			mRow.Size = UDim2.new(1, 0, 0, 30)
			mRow.BackgroundColor3 = hex("#24324A")
			mRow.ZIndex = 25
			mRow.Parent = mutWrap
			addCorner(mRow, 7)
			addStroke(mRow, mCol, 1.2, 0.35)

			local badge = Instance.new("TextLabel")
			badge.Size = UDim2.fromOffset(22, 22)
			badge.Position = UDim2.new(0, 5, 0.5, -11)
			badge.BackgroundColor3 = mCol
			badge.Font = Enum.Font.GothamBold
			badge.Text = mDef.icon
			badge.TextColor3 = if mo.mutationId == "Void" then Color3.fromRGB(245, 235, 255) else hex("#141B2D")
			badge.TextSize = 13
			badge.ZIndex = 26
			badge.Parent = mRow
			addCorner(badge, 11)

			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -110, 1, 0)
			label.Position = UDim2.new(0, 34, 0, 0)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamSemibold
			label.Text = string.format("%s (%s)", mDef.nameFr, sourceLabelFr(mo.source))
			label.TextColor3 = if mo.mutationId == "Void" then hex("#D8B4FE") else mCol
			label.TextSize = 12
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.ZIndex = 26
			label.Parent = mRow

			local pctLbl = Instance.new("TextLabel")
			pctLbl.Size = UDim2.new(0, 70, 1, 0)
			pctLbl.Position = UDim2.new(1, -76, 0, 0)
			pctLbl.BackgroundTransparency = 1
			pctLbl.Font = Enum.Font.GothamBold
			pctLbl.Text = formatPct(mo)
			pctLbl.TextColor3 = hex("#F8FAFC")
			pctLbl.TextSize = 13
			pctLbl.TextXAlignment = Enum.TextXAlignment.Right
			pctLbl.ZIndex = 26
			pctLbl.Parent = mRow
		end
	end

	-- 4. Revenu projeté (min / moyen / max)
	local minBi = parseBig(preview.incomeMin)
	local avgBi = parseBig(preview.incomeAvg)
	local maxBi = parseBig(preview.incomeMax)
	local incCard = Instance.new("TextLabel")
	incCard.Size = UDim2.new(1, 0, 0, 34)
	incCard.BackgroundColor3 = hex("#12263A")
	incCard.Font = Enum.Font.GothamBold
	incCard.Text = string.format(
		"💰 Revenu projeté : Min +%s/s  •  Moy +%s/s  •  Max +%s/s",
		BigInt.formatCompactFloor(minBi),
		BigInt.formatCompactFloor(avgBi),
		BigInt.formatCompactFloor(maxBi)
	)
	incCard.TextColor3 = hex("#6EE7B7")
	incCard.TextScaled = true
	incCard.LayoutOrder = nextOrder()
	incCard.ZIndex = 25
	incCard.Parent = self.previewCard
	addCorner(incCard, 8)
	local ic = Instance.new("UITextSizeConstraint")
	ic.MinTextSize = 10
	ic.MaxTextSize = 13
	ic.Parent = incCard

	-- 5. Stabilisateur Génétique (Post-Dc si débloqué)
	local upgrades = self.state and self.state.profile and self.state.profile.upgrades or {}
	local stabCostBi = parseBig(preview.stabilizationCost or "0")
	local balanceBi = parseBig(self.state and self.state.profile and self.state.profile.coins or "0")
	local canAffordStab = BigInt.gte(balanceBi, stabCostBi)

	if upgrades.traitStabilizer == true and preview.availableStabilizeTraits and #preview.availableStabilizeTraits > 0 then
		local stabTitle = Instance.new("TextLabel")
		stabTitle.Size = UDim2.new(1, 0, 0, 20)
		stabTitle.BackgroundTransparency = 1
		stabTitle.Font = Enum.Font.GothamBold
		stabTitle.Text = "🧬 Stabilisateur de Traits (100 % sur 1 trait hérité) :"
		stabTitle.TextColor3 = hex("#C4B5FD")
		stabTitle.TextSize = 12
		stabTitle.TextXAlignment = Enum.TextXAlignment.Left
		stabTitle.LayoutOrder = nextOrder()
		stabTitle.ZIndex = 24
		stabTitle.Parent = self.previewCard

		local stabRow = Instance.new("Frame")
		stabRow.Size = UDim2.new(1, 0, 0, 0)
		stabRow.AutomaticSize = Enum.AutomaticSize.Y
		stabRow.BackgroundTransparency = 1
		stabRow.LayoutOrder = nextOrder()
		stabRow.ZIndex = 24
		stabRow.Parent = self.previewCard

		local sGrid = Instance.new("UIGridLayout")
		sGrid.CellSize = UDim2.new(0.33, -4, 0, 32)
		sGrid.CellPadding = UDim2.new(0, 5, 0, 5)
		sGrid.Parent = stabRow

		local options: { { id: string?, label: string } } = { { id = nil, label = "Aucun (Gratuit)" } }
		for _, traitId in ipairs(preview.availableStabilizeTraits) do
			local mDef = GameConfig.MUTATIONS[traitId]
			local lbl = if mDef then (mDef.icon .. " " .. mDef.nameFr) elseif traitId == "Titanic" then "⬆ Titanesque" else tostring(traitId)
			table.insert(options, { id = traitId, label = lbl })
		end

		for _, opt in ipairs(options) do
			local selected = (self.stabilizedTrait == opt.id)
			local btn = Instance.new("TextButton")
			btn.BackgroundColor3 = if selected then hex("#7C3AED") else hex("#24324A")
			btn.Font = Enum.Font.GothamBold
			btn.Text = opt.label
			btn.TextColor3 = hex("#F8FAFC")
			btn.TextScaled = true
			btn.ZIndex = 25
			btn.Parent = stabRow
			addCorner(btn, 7)
			local tc = Instance.new("UITextSizeConstraint")
			tc.MinTextSize = 9
			tc.MaxTextSize = 12
			tc.Parent = btn
			btn.MouseButton1Click:Connect(function()
				self.stabilizedTrait = opt.id
				self.confirmStep = false
				self:_requestPreview()
			end)
		end

		if self.stabilizedTrait ~= nil then
			local costLbl = Instance.new("TextLabel")
			costLbl.Size = UDim2.new(1, 0, 0, 22)
			costLbl.BackgroundTransparency = 1
			costLbl.Font = Enum.Font.GothamSemibold
			costLbl.Text = string.format(
				"Coût de stabilisation exact : %s pièces (%s)",
				BigInt.formatCompactCeil(stabCostBi),
				BigInt.formatExact(stabCostBi)
			)
			costLbl.TextColor3 = if canAffordStab then hex("#FDE68A") else hex("#F87171")
			costLbl.TextSize = 12
			costLbl.TextXAlignment = Enum.TextXAlignment.Left
			costLbl.LayoutOrder = nextOrder()
			costLbl.ZIndex = 24
			costLbl.Parent = self.previewCard
		end
	end

	-- 6. Bouton Fusionner + étape de confirmation explicite
	if not self.confirmStep then
		local fuseBtn = Instance.new("TextButton")
		fuseBtn.Name = "FuseButton"
		fuseBtn.Size = UDim2.new(1, 0, 0, 44)
		fuseBtn.BackgroundColor3 = if canAffordStab then hex("#0EA5E9") else hex("#475569")
		fuseBtn.Active = canAffordStab and not self.busy
		fuseBtn.AutoButtonColor = canAffordStab
		fuseBtn.Font = Enum.Font.GothamBold
		fuseBtn.Text = if not canAffordStab
			then "Solde insuffisant pour la stabilisation"
			else "🧪 Fusionner ces 2 parents"
		fuseBtn.TextColor3 = if canAffordStab then Color3.new(1, 1, 1) else hex("#94A3B8")
		fuseBtn.TextSize = 15
		fuseBtn.LayoutOrder = nextOrder()
		fuseBtn.ZIndex = 25
		fuseBtn.Parent = self.previewCard
		addCorner(fuseBtn, 10)
		fuseBtn.MouseButton1Click:Connect(function()
			if not canAffordStab or self.busy then
				return
			end
			self.confirmStep = true
			self:_renderPreview()
		end)
	else
		local confirmBox = Instance.new("Frame")
		confirmBox.Size = UDim2.new(1, 0, 0, 0)
		confirmBox.AutomaticSize = Enum.AutomaticSize.Y
		confirmBox.BackgroundColor3 = hex("#2D1A18")
		confirmBox.LayoutOrder = nextOrder()
		confirmBox.ZIndex = 25
		confirmBox.Parent = self.previewCard
		addCorner(confirmBox, 10)
		addStroke(confirmBox, hex("#F97316"), 1.8, 0.1)

		local cPad = Instance.new("UIPadding")
		cPad.PaddingLeft = UDim.new(0, 10)
		cPad.PaddingRight = UDim.new(0, 10)
		cPad.PaddingTop = UDim.new(0, 8)
		cPad.PaddingBottom = UDim.new(0, 8)
		cPad.Parent = confirmBox

		local cL = Instance.new("UIListLayout")
		cL.FillDirection = Enum.FillDirection.Vertical
		cL.Padding = UDim.new(0, 8)
		cL.Parent = confirmBox

		local cMsg = Instance.new("TextLabel")
		cMsg.Size = UDim2.new(1, 0, 0, 0)
		cMsg.AutomaticSize = Enum.AutomaticSize.Y
		cMsg.BackgroundTransparency = 1
		cMsg.Font = Enum.Font.GothamBold
		cMsg.Text = "Confirmer la fusion ? Les 2 parents seront définitivement consommés."
		cMsg.TextColor3 = hex("#FDBA74")
		cMsg.TextSize = 13
		cMsg.TextWrapped = true
		cMsg.ZIndex = 26
		cMsg.Parent = confirmBox

		local btnRow = Instance.new("Frame")
		btnRow.Size = UDim2.new(1, 0, 0, 42)
		btnRow.BackgroundTransparency = 1
		btnRow.ZIndex = 26
		btnRow.Parent = confirmBox
		local bL = Instance.new("UIListLayout")
		bL.FillDirection = Enum.FillDirection.Horizontal
		bL.Padding = UDim.new(0, 8)
		bL.Parent = btnRow

		local cancelBtn = Instance.new("TextButton")
		cancelBtn.Size = UDim2.new(0.4, -4, 1, 0)
		cancelBtn.BackgroundColor3 = hex("#334155")
		cancelBtn.Font = Enum.Font.GothamBold
		cancelBtn.Text = "Annuler"
		cancelBtn.TextColor3 = Color3.new(1, 1, 1)
		cancelBtn.TextSize = 14
		cancelBtn.ZIndex = 27
		cancelBtn.Parent = btnRow
		addCorner(cancelBtn, 8)
		cancelBtn.MouseButton1Click:Connect(function()
			self.confirmStep = false
			self:_renderPreview()
		end)

		local yesBtn = Instance.new("TextButton")
		yesBtn.Size = UDim2.new(0.6, -4, 1, 0)
		yesBtn.BackgroundColor3 = hex("#22C55E")
		yesBtn.Font = Enum.Font.GothamBold
		yesBtn.Text = if self.busy then "Fusion en cours..." else "✓ Confirmer la fusion"
		yesBtn.TextColor3 = Color3.new(1, 1, 1)
		yesBtn.TextSize = 14
		yesBtn.ZIndex = 27
		yesBtn.Parent = btnRow
		addCorner(yesBtn, 8)
		yesBtn.MouseButton1Click:Connect(function()
			if self.busy or not self.parentIdA or not self.parentIdB then
				return
			end
			self:_executeFusion()
		end)
	end
end

function LabUI:_executeFusion()
	if not self.parentIdA or not self.parentIdB then
		return
	end
	self.busy = true
	self:_renderPreview()

	local idA = self.parentIdA
	local idB = self.parentIdB
	local stab = self.stabilizedTrait

	task.spawn(function()
		local resp = self.callbacks.onFuseCreatures(idA, idB, stab)
		self.busy = false
		self.confirmStep = false

		if resp and resp.ok and resp.data then
			local child = resp.data.creature or resp.data.child or resp.data
			self.parentIdA = nil
			self.parentIdB = nil
			self.stabilizedTrait = nil
			self.currentPreview = nil
			self:_showFusionResult(child, resp.data.isNewSpecies == true, resp.data.isNewRecipe == true)
		else
			local errCode = if resp then tostring(resp.code) else "ERR_FUSION"
			local errFr = if errCode == "ERR_PARENT_LOCKED"
				then "Un parent est verrouillé (favori). Retirez le cadenas dans l'Inventaire."
				elseif errCode == "ERR_SAME_PARENT" then "Choisissez deux créatures différentes."
				elseif errCode == "ERR_INSUFFICIENT_COINS" then "Solde insuffisant pour la stabilisation."
				elseif errCode == "ERR_STABILIZER_LOCKED" then "Débloquez d'abord le Stabilisateur Génétique."
				elseif errCode == "ERR_BUSY" then "Une fusion est déjà en cours, patientez un instant."
				elseif errCode == "ERR_INTERNAL_ROLLBACK" then "Incident technique : vos parents et pièces ont été conservés intacts."
				else ("Fusion refusée : " .. errCode)
			self.callbacks.onToast(errFr, hex("#F87171"))
			self:_renderPreview()
		end
	end)
end

function LabUI:_showFusionResult(creature: { [string]: any }, isNewSpecies: boolean, isNewRecipe: boolean)
	self.lastResultCreature = creature
	self:_clearChildrenExceptLayout(self.resultScroll)

	local spDef = GameConfig.SPECIES[creature.speciesId]
	local nameFr = if spDef then spDef.nameFr else tostring(creature.speciesId)
	local szDef = GameConfig.SIZES[creature.size or "Normal"]

	local settings = self.state and self.state.profile and self.state.profile.settings or {}
	local fast = settings.fastReveal == true

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local banner = Instance.new("TextLabel")
	banner.Size = UDim2.new(1, 0, 0, 32)
	banner.BackgroundTransparency = 1
	banner.Font = Enum.Font.GothamBold
	banner.Text = if isNewSpecies then "✨ NOUVELLE ESPÈCE DÉCOUVERTE !" elseif isNewRecipe then "📖 NOUVELLE RECETTE DÉCOUVERTE !" else "🧪 Fusion réussie !"
	banner.TextColor3 = hex("#FDE68A")
	banner.TextSize = 18
	banner.LayoutOrder = nextOrder()
	banner.ZIndex = 32
	banner.Parent = self.resultScroll

	local speciesTitle = Instance.new("TextLabel")
	speciesTitle.Size = UDim2.new(1, 0, 0, 40)
	speciesTitle.BackgroundColor3 = hex("#1E293B")
	speciesTitle.Font = Enum.Font.GothamBold
	speciesTitle.Text = string.format(
		"%s  •  Génération %d  •  Taille %s",
		nameFr,
		tonumber(creature.generation) or 2,
		if szDef then szDef.nameFr else tostring(creature.size or "Normale")
	)
	speciesTitle.TextColor3 = hex(if spDef then spDef.primaryColorHex else "#3AD6FF")
	speciesTitle.TextScaled = true
	speciesTitle.LayoutOrder = nextOrder()
	speciesTitle.ZIndex = 32
	speciesTitle.Parent = self.resultScroll
	addCorner(speciesTitle, 10)
	local stc = Instance.new("UITextSizeConstraint")
	stc.MinTextSize = 12
	stc.MaxTextSize = 18
	stc.Parent = speciesTitle

	-- Mutations obtenues (icône + texte + couleur)
	local muts = creature.mutations or {}
	local mutTextParts = {}
	for _, mId in ipairs(muts) do
		local mDef = GameConfig.MUTATIONS[mId]
		if mDef then
			table.insert(mutTextParts, mDef.icon .. " " .. mDef.nameFr)
		end
	end
	local mutSummary = Instance.new("TextLabel")
	mutSummary.Size = UDim2.new(1, 0, 0, 28)
	mutSummary.BackgroundTransparency = 1
	mutSummary.Font = Enum.Font.GothamSemibold
	mutSummary.Text = if #mutTextParts > 0 then ("Mutations : " .. table.concat(mutTextParts, "  •  ")) else "Mutations : Aucune"
	mutSummary.TextColor3 = hex("#E2E8F0")
	mutSummary.TextSize = 14
	mutSummary.TextWrapped = true
	mutSummary.LayoutOrder = nextOrder()
	mutSummary.ZIndex = 32
	mutSummary.Parent = self.resultScroll

	-- Lignée conservée & revenu individuel
	local incBi = Genetics.computeCreatureIncomePerSec(creature, self.state and self.state.profile, nil)
	local pSpecies = creature.parentSpecies or {}
	local pAName = if pSpecies[1] and GameConfig.SPECIES[pSpecies[1]] then GameConfig.SPECIES[pSpecies[1]].nameFr else "?"
	local pBName = if pSpecies[2] and GameConfig.SPECIES[pSpecies[2]] then GameConfig.SPECIES[pSpecies[2]].nameFr else "?"

	local infoLbl = Instance.new("TextLabel")
	infoLbl.Size = UDim2.new(1, 0, 0, 44)
	infoLbl.BackgroundTransparency = 1
	infoLbl.Font = Enum.Font.GothamMedium
	infoLbl.Text = string.format(
		"Lignée : %s × %s\nRevenu estimé : +%s pièces/s%s",
		pAName,
		pBName,
		BigInt.formatCompactFloor(incBi),
		if creature.slotIndex ~= nil then ("\nPlacé automatiquement sur l'emplacement #" .. tostring(creature.slotIndex)) else ""
	)
	infoLbl.TextColor3 = hex("#6EE7B7")
	infoLbl.TextSize = 13
	infoLbl.TextWrapped = true
	infoLbl.LayoutOrder = nextOrder()
	infoLbl.ZIndex = 32
	infoLbl.Parent = self.resultScroll

	-- Actions immédiates : Placer / Verrouiller / Garder
	local actionsRow = Instance.new("Frame")
	actionsRow.Size = UDim2.new(1, 0, 0, 42)
	actionsRow.BackgroundTransparency = 1
	actionsRow.LayoutOrder = nextOrder()
	actionsRow.ZIndex = 32
	actionsRow.Parent = self.resultScroll
	local aL = Instance.new("UIListLayout")
	aL.FillDirection = Enum.FillDirection.Horizontal
	aL.HorizontalAlignment = Enum.HorizontalAlignment.Center
	aL.Padding = UDim.new(0, 8)
	aL.Parent = actionsRow

	if creature.slotIndex == nil then
		local placeBtn = Instance.new("TextButton")
		placeBtn.Size = UDim2.new(0.32, -4, 1, 0)
		placeBtn.BackgroundColor3 = hex("#22C55E")
		placeBtn.Font = Enum.Font.GothamBold
		placeBtn.Text = "Placer"
		placeBtn.TextColor3 = Color3.new(1, 1, 1)
		placeBtn.TextSize = 13
		placeBtn.ZIndex = 33
		placeBtn.Parent = actionsRow
		addCorner(placeBtn, 8)
		placeBtn.MouseButton1Click:Connect(function()
			self.callbacks.onPlaceCreature(creature.id)
			placeBtn.Text = "Placé ✓"
			placeBtn.Active = false
			placeBtn.BackgroundColor3 = hex("#334155")
		end)
	end

	local lockBtn = Instance.new("TextButton")
	lockBtn.Size = UDim2.new(0.32, -4, 1, 0)
	lockBtn.BackgroundColor3 = hex("#F59E0B")
	lockBtn.Font = Enum.Font.GothamBold
	lockBtn.Text = "🔒 Favori"
	lockBtn.TextColor3 = hex("#141B2D")
	lockBtn.TextSize = 13
	lockBtn.ZIndex = 33
	lockBtn.Parent = actionsRow
	addCorner(lockBtn, 8)
	lockBtn.MouseButton1Click:Connect(function()
		self.callbacks.onToggleLock(creature.id)
		lockBtn.Text = "🔒 Verrouillé"
	end)

	local keepBtn = Instance.new("TextButton")
	keepBtn.Size = UDim2.new(0.32, -4, 1, 0)
	keepBtn.BackgroundColor3 = hex("#0EA5E9")
	keepBtn.Font = Enum.Font.GothamBold
	keepBtn.Text = "Continuer"
	keepBtn.TextColor3 = Color3.new(1, 1, 1)
	keepBtn.TextSize = 13
	keepBtn.ZIndex = 33
	keepBtn.Parent = actionsRow
	addCorner(keepBtn, 8)
	keepBtn.MouseButton1Click:Connect(function()
		self.resultPanel.Visible = false
		self:_refreshAll()
	end)

	-- Prochaine piste du Carnet
	local discoveredRecipes = (self.state and self.state.profile and self.state.profile.codex and self.state.profile.codex.discoveredRecipes) or {}
	local nextHint = "Toutes les recettes principales sont découvertes ! Visez 5 mutations simultanées et les paliers Dc/Vg !"
	for _, recId in ipairs(GameConfig.RECIPE_ORDER) do
		if not discoveredRecipes[recId] then
			local rec = GameConfig.RECIPES[recId]
			if rec then
				nextHint = "📖 Prochaine piste du Carnet : " .. rec.hintFr
				break
			end
		end
	end
	local leadCard = Instance.new("TextLabel")
	leadCard.Size = UDim2.new(1, 0, 0, 0)
	leadCard.AutomaticSize = Enum.AutomaticSize.Y
	leadCard.BackgroundColor3 = hex("#1E293B")
	leadCard.Font = Enum.Font.GothamMedium
	leadCard.Text = nextHint
	leadCard.TextColor3 = hex("#C4B5FD")
	leadCard.TextSize = 12
	leadCard.TextWrapped = true
	leadCard.LayoutOrder = nextOrder()
	leadCard.ZIndex = 32
	leadCard.Parent = self.resultScroll
	addCorner(leadCard, 8)
	local lp = Instance.new("UIPadding")
	lp.PaddingLeft = UDim.new(0, 10)
	lp.PaddingRight = UDim.new(0, 10)
	lp.PaddingTop = UDim.new(0, 8)
	lp.PaddingBottom = UDim.new(0, 8)
	lp.Parent = leadCard

	if fast then
		self.resultPanel.Visible = true
	else
		-- Petite pause douce de 0.35s pour marquer la naissance sans lenteur
		task.delay(0.35, function()
			if self.overlay.Visible then
				self.resultPanel.Visible = true
			end
		end)
	end
end

function LabUI:_refreshAll()
	local parentA = self:_findCreature(self.parentIdA)
	local parentB = self:_findCreature(self.parentIdB)

	self.slotABtn.Text = if parentA
		then ("Parent A ✓\n" .. self:_describeCreatureCompact(parentA) .. "\n(Cliquer pour retirer)")
		else "Parent A\n(Choisir ci-dessous)"
	self.slotBBtn.Text = if parentB
		then ("Parent B ✓\n" .. self:_describeCreatureCompact(parentB) .. "\n(Cliquer pour retirer)")
		else "Parent B\n(Choisir ci-dessous)"

	-- Remplit la grille des créatures possédées
	self:_clearChildrenExceptLayout(self.pickerGrid)
	local creatures = (self.state and self.state.profile and self.state.profile.creatures) or {}

	if #creatures == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 40)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.Text = "Aucune créature disponible. Faites éclore des œufs d'abord !"
		empty.TextColor3 = hex("#94A3B8")
		empty.TextSize = 13
		empty.ZIndex = 24
		empty.Parent = self.pickerGrid
	else
		for idx, c in ipairs(creatures) do
			local isA = (self.parentIdA == c.id)
			local isB = (self.parentIdB == c.id)
			local isLocked = (c.locked == true)
			local spDef = GameConfig.SPECIES[c.speciesId]

			local card = Instance.new("TextButton")
			card.Name = "Creature_" .. tostring(c.id)
			card.LayoutOrder = idx
			card.BackgroundColor3 = if isA then hex("#164E63") elseif isB then hex("#451A03") elseif isLocked then hex("#1A2233") else hex("#1E293B")
			card.AutoButtonColor = not isLocked
			card.Text = ""
			card.ZIndex = 24
			card.Parent = self.pickerGrid
			addCorner(card, 9)
			addStroke(
				card,
				if isA then hex("#3AD6FF") elseif isB then hex("#FFAA33") elseif isLocked then hex("#64748B") else hex("#334155"),
				if (isA or isB) then 2 else 1.2,
				0.2
			)

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -12, 0, 22)
			title.Position = UDim2.new(0, 6, 0, 5)
			title.BackgroundTransparency = 1
			title.Font = Enum.Font.GothamBold
			local tag = if isA then "[A] " elseif isB then "[B] " elseif isLocked then "🔒 " else ""
			title.Text = tag .. (if spDef then spDef.nameFr else tostring(c.speciesId)) .. " G" .. tostring(c.generation or 1)
			title.TextColor3 = if isLocked then hex("#94A3B8") else hex("#F8FAFC")
			title.TextScaled = true
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.ZIndex = 25
			title.Parent = card
			local tc1 = Instance.new("UITextSizeConstraint")
			tc1.MaxTextSize = 14
			tc1.MinTextSize = 10
			tc1.Parent = title

			local mutIcons = {}
			for _, mId in ipairs(c.mutations or {}) do
				local mDef = GameConfig.MUTATIONS[mId]
				if mDef then
					table.insert(mutIcons, mDef.icon .. mDef.nameFr)
				end
			end
			local szDef = GameConfig.SIZES[c.size or "Normal"]
			local sub = Instance.new("TextLabel")
			sub.Size = UDim2.new(1, -12, 0, 36)
			sub.Position = UDim2.new(0, 6, 0, 28)
			sub.BackgroundTransparency = 1
			sub.Font = Enum.Font.GothamMedium
			sub.Text = if isLocked
				then "Favori verrouillé (protégé contre la fusion)"
				else (
					(if szDef then szDef.nameFr else "Normale")
					.. (if c.slotIndex then (" • Slot #" .. tostring(c.slotIndex)) else " • Inventaire")
					.. (if #mutIcons > 0 then ("\n" .. table.concat(mutIcons, " ")) else "")
				)
			sub.TextColor3 = if isLocked then hex("#F59E0B") else hex("#CBD5E1")
			sub.TextSize = 11
			sub.TextWrapped = true
			sub.TextXAlignment = Enum.TextXAlignment.Left
			sub.TextYAlignment = Enum.TextYAlignment.Top
			sub.ZIndex = 25
			sub.Parent = card

			card.MouseButton1Click:Connect(function()
				if isLocked then
					self.callbacks.onToast("🔒 Créature verrouillée : retirez le cadenas dans l'Inventaire pour la fusionner.", hex("#F59E0B"))
					return
				end
				if isA then
					self.parentIdA = nil
					self.stabilizedTrait = nil
					self.confirmStep = false
					self.currentPreview = nil
				elseif isB then
					self.parentIdB = nil
					self.stabilizedTrait = nil
					self.confirmStep = false
					self.currentPreview = nil
				elseif not self.parentIdA then
					self.parentIdA = c.id
					self.stabilizedTrait = nil
					self.confirmStep = false
				elseif not self.parentIdB then
					self.parentIdB = c.id
					self.stabilizedTrait = nil
					self.confirmStep = false
				else
					-- Remplace Parent B
					self.parentIdB = c.id
					self.stabilizedTrait = nil
					self.confirmStep = false
				end
				self:_refreshAll()
				if self.parentIdA and self.parentIdB then
					self:_requestPreview()
				end
			end)
		end
	end

	self:_renderPreview()
end

return LabUI
