--!strict
--[[
	LabUI.luau
	Ecran 03 · Laboratoire de Fusion MixAMonster V3 (fidele a Planche.png cadre 3) :
	- Voile translucide #0A294A + grand titre blanc detoure "Fusion" + croix corail "x"
	- Boite de recette centrale ivoire #FDF9E8 contour #19344A sur une seule rangee horizontale
	  (Parent A + Parent B -> Silhouette 3D reelle avec '?' ou Portrait 3D si decouvert), 0 scroll sur 667x375
	- Pilule de statut sombre #173651 sous la boite (normal + confirmation nommant les 2 individus consommes)
	- Rangee d'actions fixe en bas (Chances + Fusionner / Annuler + Confirmer)
	- Sous-overlay "Chances" (especes, tailles, mutations, revenu previsionnel, stabilisateur post-Dc)
	- Sous-overlay "Selecteur de Parent" (seule la grille de tuiles bleu ciel/jaune defile)
	- Garanties serveur/client intactes (previewSeq, depliage resp.data.preview, annulation confirmStep,
	  liberation complete des ViewportFrames a la fermeture)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))

local ClientFolder = script.Parent
local PortraitReveal = require(ClientFolder:WaitForChild("PortraitReveal"))
local UIThemeV3 = require(ClientFolder:WaitForChild("UIThemeV3"))

local LabUI = {}
LabUI.__index = LabUI

local C = UIThemeV3.COLORS

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local MUTATION_META: { [string]: { symbol: string, dot: Color3 } } = {
	Golden = { symbol = "★", dot = hex("#FFB51E") },
	Frozen = { symbol = "❄", dot = hex("#39A5EE") },
	Electric = { symbol = "⚡", dot = hex("#2CC9F0") },
	Galaxy = { symbol = GameConfig.MUTATIONS.Galaxy.icon, dot = hex("#8B4EF6") },
	Void = { symbol = "◉", dot = hex("#6F3AA8") },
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

local function formatPct(entry: any): string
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

local function describeIndividual(c: any, other: any?): string
	local spDef = GameConfig.SPECIES[c.speciesId]
	local nameFr = if spDef then spDef.nameFr else tostring(c.speciesId)
	local tags: { string } = {}

	if c.slotIndex ~= nil then
		table.insert(tags, "#" .. tostring(c.slotIndex))
	else
		table.insert(tags, "Sac")
	end

	local sameSpecies = (other ~= nil and other.speciesId == c.speciesId)
	if sameSpecies then
		local gen = tonumber(c.generation) or 1
		if gen >= 2 then
			table.insert(tags, "G" .. tostring(gen))
		end
		local muts = Genetics.sortMutations(c.mutations)
		if #muts > 0 then
			local mDef = GameConfig.MUTATIONS[muts[1]]
			if mDef then
				table.insert(tags, mDef.nameFr)
			end
		elseif c.size and c.size ~= "Normal" then
			local szDef = GameConfig.SIZES[c.size]
			if szDef then
				table.insert(tags, szDef.nameFr)
			end
		elseif c.slotIndex == nil and other and other.slotIndex == nil then
			-- Distinguer deux individus semblables dans le sac par le suffixe court d'ID
			local shortId = string.sub(tostring(c.id or ""), -3)
			if #shortId > 0 then
				table.insert(tags, shortId)
			end
		end
	end

	return string.format("%s (%s)", nameFr, table.concat(tags, " · "))
end

export type LabCallbacks = {
	onPreviewFusion: (idA: string, idB: string, stabilizedTrait: string?) -> any,
	onFuseCreatures: (idA: string, idB: string, stabilizedTrait: string?) -> any,
	onFusionCompleted: ((resp: any, parentASnapshot: any, parentBSnapshot: any) -> ())?,
	onModalVisibilityChanged: ((boolean) -> ())?,
	onToggleLock: ((creatureId: string) -> ())?,
	onPlaceCreature: ((creatureId: string) -> ())?,
	onToast: ((msg: string, color: Color3?) -> ())?,
	onClosed: (() -> ())?,
}

function LabUI.new(screenGui: ScreenGui, callbacks: LabCallbacks): any
	local self: any = setmetatable({}, LabUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any
	self.parentIdA = nil :: string?
	self.parentIdB = nil :: string?
	self.stabilizedTrait = nil :: string?
	self.currentPreview = nil :: any
	self.previewLoading = false
	self.confirmStep = false
	self.detailsOpen = false
	self.pickerTarget = nil :: string? -- "A" | "B" | nil
	self.busy = false
	self.previewSeq = 0
	self.previewContextKey = ""
	self.lastGridSig = ""
	self.lastSlotsSig = ""
	self.isVisible = false

	self:_buildWindow()
	return self
end

function LabUI._notifyToast(self: any, msg: string, color: Color3?)
	if self.callbacks.onToast then
		self.callbacks.onToast(msg, color)
	end
end

function LabUI._buildWindow(self: any)
	-- Voile translucide #0A294A bloquant les clics 3D
	local overlay = UIThemeV3.createShadeBackdrop(self.gui, "LabModalOverlay", 20)

	-- Grand titre blanc detoure "Fusion" en haut au centre
	UIThemeV3.createOutlinedTitle(overlay, "Fusion", 38, UDim2.fromScale(0.5, 0.10), 22, "LabTitle")

	-- Croix corail "x" en haut a droite
	UIThemeV3.createCloseButton(overlay, function()
		self:close()
	end, 30)

	-- Pilule contexte meteo / arc discrete (affichee uniquement si meteo != clear ou arc actif)
	local weatherPill, weatherPillLbl = UIThemeV3.createPillTag(overlay, {
		name = "WeatherContextPill",
		text = "",
		style = "notice",
		position = UDim2.new(0, 14, 0, 14),
		anchorPoint = Vector2.new(0, 0),
		textSize = 13,
		zIndex = 26,
		minWidth = 80,
	})
	weatherPill.Visible = false

	------------------------------------------------------------------
	-- Boite de recette centrale ivoire #FDF9E8 contour #19344A
	-- (1 seule rangee horizontale, 0 scroll sur 667x375)
	------------------------------------------------------------------
	local recipeBox = UIThemeV3.createCardBox(overlay, {
		name = "RecipeBox",
		position = UDim2.fromScale(0.5, 0.42),
		size = UDim2.new(0.84, 0, 0.42, 0),
		cornerRadius = 16,
		zIndex = 22,
		bgColor = C.IVORY_BOX,
	})
	local rbCons = Instance.new("UISizeConstraint")
	rbCons.MinSize = Vector2.new(300, 132)
	rbCons.MaxSize = Vector2.new(640, 210)
	rbCons.Parent = recipeBox

	local compRow = Instance.new("Frame")
	compRow.Name = "CompositionRow"
	compRow.AnchorPoint = Vector2.new(0.5, 0.5)
	compRow.Position = UDim2.fromScale(0.5, 0.5)
	compRow.Size = UDim2.new(1, -18, 1, -14)
	compRow.BackgroundTransparency = 1
	compRow.ZIndex = 23
	compRow.Parent = recipeBox

	-- 1. Bouton Portrait Parent A (toucher ouvre le selecteur Parent A)
	local slotA = Instance.new("TextButton")
	slotA.Name = "SlotA"
	slotA.Position = UDim2.fromScale(0.0, 0.04)
	slotA.Size = UDim2.fromScale(0.28, 0.92)
	slotA.BackgroundColor3 = C.IVORY
	slotA.AutoButtonColor = false
	slotA.Text = ""
	slotA.ZIndex = 24
	slotA.Parent = compRow
	UIThemeV3.addCorner(slotA, 12)
	local slotAStroke = UIThemeV3.addBorderStroke(slotA, C.INK, 2.2, 0)
	slotA.Activated:Connect(function()
		if self.busy then
			return
		end
		self:_openParentPicker("A")
	end)

	-- 2. Signe '+' gras #19344A
	local plusLbl = Instance.new("TextLabel")
	plusLbl.Name = "PlusSign"
	plusLbl.Position = UDim2.fromScale(0.28, 0)
	plusLbl.Size = UDim2.fromScale(0.06, 1)
	plusLbl.BackgroundTransparency = 1
	plusLbl.Font = UIThemeV3.FONTS.DISPLAY
	plusLbl.Text = "+"
	plusLbl.TextColor3 = C.INK
	plusLbl.TextSize = 28
	plusLbl.ZIndex = 24
	plusLbl.Parent = compRow

	-- 3. Bouton Portrait Parent B (toucher ouvre le selecteur Parent B)
	local slotB = Instance.new("TextButton")
	slotB.Name = "SlotB"
	slotB.Position = UDim2.fromScale(0.34, 0.04)
	slotB.Size = UDim2.fromScale(0.28, 0.92)
	slotB.BackgroundColor3 = C.IVORY
	slotB.AutoButtonColor = false
	slotB.Text = ""
	slotB.ZIndex = 24
	slotB.Parent = compRow
	UIThemeV3.addCorner(slotB, 12)
	local slotBStroke = UIThemeV3.addBorderStroke(slotB, C.INK, 2.2, 0)
	slotB.Activated:Connect(function()
		if self.busy then
			return
		end
		self:_openParentPicker("B")
	end)

	local function arrowPart(x: number, y: number, length: number, angle: number)
		local line = Instance.new("Frame")
		line.Name = "ArrowSign"
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.new(0.66, x, 0.5, y)
		line.Size = UDim2.fromOffset(length, 4)
		line.Rotation = angle
		line.BackgroundColor3 = C.INK
		line.BorderSizePixel = 0
		line.ZIndex = 24
		line.Parent = compRow
		UIThemeV3.addCorner(line, 2)
	end
	arrowPart(0, 0, 20, 0)
	arrowPart(6, -4, 13, 45)
	arrowPart(6, 4, 13, -45)

	-- 5. Cadre Descendant probable (Silhouette 3D + '?' ou Portrait 3D decouvert + pastille taux)
	local resultSlot = Instance.new("Frame")
	resultSlot.Name = "ResultPreviewSlot"
	resultSlot.Position = UDim2.fromScale(0.70, 0.02)
	resultSlot.Size = UDim2.fromScale(0.30, 0.96)
	resultSlot.BackgroundTransparency = 1
	resultSlot.BorderSizePixel = 0
	resultSlot.ClipsDescendants = true
	resultSlot.ZIndex = 24
	resultSlot.Parent = compRow

	------------------------------------------------------------------
	-- Confirmation de fusion
	------------------------------------------------------------------
	local statusPill, statusPillLbl = UIThemeV3.createPillTag(overlay, {
		name = "StatusNoticePill",
		text = "Choisis 2 parents à fusionner",
		style = "notice",
		position = UDim2.fromScale(0.5, 0.69),
		anchorPoint = Vector2.new(0.5, 0.5),
		textSize = 14,
		zIndex = 25,
		minWidth = 220,
	})
	statusPill.AutomaticSize = Enum.AutomaticSize.None
	statusPill.Size = UDim2.new(0.68, 0, 0, 36)
	statusPillLbl.AutomaticSize = Enum.AutomaticSize.None
	statusPillLbl.Size = UDim2.fromScale(1, 1)
	local spCons = Instance.new("UISizeConstraint")
	spCons.MaxSize = Vector2.new(470, 44)
	spCons.Parent = statusPill
	statusPillLbl.TextScaled = true
	local statusLimit = Instance.new("UITextSizeConstraint")
	statusLimit.MaxTextSize = 20
	statusLimit.Parent = statusPillLbl

	------------------------------------------------------------------
	-- Rangee d'actions en bas (~85 % hauteur, toujours visible sans scroll)
	------------------------------------------------------------------
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "BottomActionBar"
	bottomBar.AnchorPoint = Vector2.new(0.5, 0.5)
	bottomBar.Position = UDim2.fromScale(0.5, 0.85)
	bottomBar.Size = UDim2.new(0.92, 0, 0, 52)
	bottomBar.BackgroundTransparency = 1
	bottomBar.ZIndex = 25
	bottomBar.Parent = overlay

	-- Mode normal : Chances + Fusionner
	local normalRow = Instance.new("Frame")
	normalRow.Name = "NormalActionsRow"
	normalRow.Size = UDim2.fromScale(1, 1)
	normalRow.BackgroundTransparency = 1
	normalRow.ZIndex = 25
	normalRow.Parent = bottomBar

	local normalLayout = Instance.new("UIListLayout")
	normalLayout.FillDirection = Enum.FillDirection.Horizontal
	normalLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	normalLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	normalLayout.SortOrder = Enum.SortOrder.LayoutOrder
	normalLayout.Padding = UDim.new(0, 12)
	normalLayout.Parent = normalRow

	local detailsHandle = UIThemeV3.createButton(normalRow, {
		name = "DetailsButton",
		text = "Chances",
		style = "ivory",
		size = UDim2.fromOffset(118, 48),
		layoutOrder = 1,
		textSize = 18,
		cornerRadius = 12,
		zIndex = 26,
		useDisplayFont = true,
		onActivated = function()
			if self.currentPreview and not self.currentPreview.errorMessage then
				self.detailsOpen = true
				self:_renderDetailsDrawer()
			end
		end,
	})

	local fuseHandle = UIThemeV3.createButton(normalRow, {
		name = "FuseButton",
		text = "Fusionner",
		style = "cta",
		size = UDim2.fromOffset(188, 50),
		layoutOrder = 2,
		textSize = 20,
		cornerRadius = 13,
		zIndex = 26,
		useDisplayFont = true,
		onActivated = function()
			if not self:_canEnterConfirm() then
				return
			end
			self.confirmStep = true
			self:_renderStatusPill()
			self:_renderActionBar()
		end,
	})

	-- Mode confirmation : Annuler + Confirmer
	local confirmRow = Instance.new("Frame")
	confirmRow.Name = "ConfirmRow"
	confirmRow.Size = UDim2.fromScale(1, 1)
	confirmRow.BackgroundTransparency = 1
	confirmRow.Visible = false
	confirmRow.ZIndex = 25
	confirmRow.Parent = bottomBar

	local confirmLayout = Instance.new("UIListLayout")
	confirmLayout.FillDirection = Enum.FillDirection.Horizontal
	confirmLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	confirmLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	confirmLayout.SortOrder = Enum.SortOrder.LayoutOrder
	confirmLayout.Padding = UDim.new(0, 12)
	confirmLayout.Parent = confirmRow

	UIThemeV3.createButton(confirmRow, {
		name = "CancelConfirmButton",
		text = "Annuler",
		style = "ivory",
		size = UDim2.fromOffset(124, 48),
		layoutOrder = 1,
		textSize = 18,
		cornerRadius = 12,
		zIndex = 26,
		useDisplayFont = true,
		onActivated = function()
			if self.busy then
				return
			end
			self.confirmStep = false
			self:_renderStatusPill()
			self:_renderActionBar()
		end,
	})

	local confirmHandle = UIThemeV3.createButton(confirmRow, {
		name = "ConfirmFuseButton",
		text = "Confirmer",
		style = "coral",
		size = UDim2.fromOffset(188, 50),
		layoutOrder = 2,
		textSize = 20,
		cornerRadius = 13,
		zIndex = 26,
		useDisplayFont = true,
		onActivated = function()
			if self.busy or not self:_canEnterConfirm() then
				return
			end
			self:_executeFusion()
		end,
	})

	------------------------------------------------------------------
	-- Sous-overlay 1 : Panneau "Chances" (bouton Retour bleu clair #79EDFF)
	------------------------------------------------------------------
	local drawerScrim = UIThemeV3.createShadeBackdrop(overlay, "DetailsDrawerScrim", 36, function()
		self.detailsOpen = false
		self:_closeDetailsDrawer()
	end)

	local drawerCard = UIThemeV3.createCardBox(drawerScrim, {
		name = "DetailsDrawerCard",
		position = UDim2.fromScale(0.5, 0.5),
		size = UDim2.new(0.88, 0, 0.86, 0),
		cornerRadius = 16,
		zIndex = 38,
		bgColor = C.IVORY_BOX,
	})
	drawerCard.ClipsDescendants = true
	local dCardCons = Instance.new("UISizeConstraint")
	dCardCons.MinSize = Vector2.new(310, 280)
	dCardCons.MaxSize = Vector2.new(640, 460)
	dCardCons.Parent = drawerCard

	local dHeader = Instance.new("Frame")
	dHeader.Name = "DrawerHeader"
	dHeader.Size = UDim2.new(1, 0, 0, 52)
	dHeader.BackgroundTransparency = 1
	dHeader.BorderSizePixel = 0
	dHeader.ZIndex = 39
	dHeader.Parent = drawerCard

	local dDivider = Instance.new("Frame")
	dDivider.AnchorPoint = Vector2.new(0, 1)
	dDivider.Position = UDim2.fromScale(0, 1)
	dDivider.Size = UDim2.new(1, 0, 0, 2)
	dDivider.BackgroundColor3 = C.INK
	dDivider.BackgroundTransparency = 0.82
	dDivider.BorderSizePixel = 0
	dDivider.ZIndex = 40
	dDivider.Parent = dHeader

	local dTitle = Instance.new("TextLabel")
	dTitle.Position = UDim2.new(0, 16, 0, 0)
	dTitle.Size = UDim2.new(1, -130, 1, 0)
	dTitle.BackgroundTransparency = 1
	dTitle.Font = UIThemeV3.FONTS.DISPLAY
	dTitle.Text = "Chances de fusion"
	dTitle.TextColor3 = C.INK
	dTitle.TextSize = 22
	dTitle.TextXAlignment = Enum.TextXAlignment.Left
	dTitle.ZIndex = 40
	dTitle.Parent = dHeader

	UIThemeV3.createButton(dHeader, {
		name = "CloseDetailsButton",
		text = "Retour",
		style = "blue",
		size = UDim2.fromOffset(96, 38),
		position = UDim2.new(1, -12, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		textSize = 15,
		cornerRadius = 10,
		zIndex = 41,
		useDisplayFont = true,
		onActivated = function()
			self.detailsOpen = false
			self:_closeDetailsDrawer()
		end,
	})

	local drawerScroll = Instance.new("ScrollingFrame")
	drawerScroll.Name = "DetailsScroll"
	drawerScroll.Position = UDim2.new(0, 0, 0, 52)
	drawerScroll.Size = UDim2.new(1, 0, 1, -52)
	drawerScroll.BackgroundTransparency = 1
	drawerScroll.BorderSizePixel = 0
	drawerScroll.ScrollBarThickness = 5
	drawerScroll.ScrollBarImageColor3 = C.INK
	drawerScroll.ScrollBarImageTransparency = 0.55
	drawerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	drawerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	drawerScroll.ZIndex = 39
	drawerScroll.Parent = drawerCard

	local dPad = Instance.new("UIPadding")
	dPad.PaddingLeft = UDim.new(0, 14)
	dPad.PaddingRight = UDim.new(0, 14)
	dPad.PaddingTop = UDim.new(0, 10)
	dPad.PaddingBottom = UDim.new(0, 14)
	dPad.Parent = drawerScroll

	local dList = Instance.new("UIListLayout")
	dList.FillDirection = Enum.FillDirection.Vertical
	dList.SortOrder = Enum.SortOrder.LayoutOrder
	dList.Padding = UDim.new(0, 8)
	dList.Parent = drawerScroll

	------------------------------------------------------------------
	-- Sous-overlay 2 : Selecteur de Parent (seule la grille de tuiles defile)
	------------------------------------------------------------------
	local pickerScrim = UIThemeV3.createShadeBackdrop(overlay, "ParentPickerScrim", 36, function()
		self:_closeParentPicker()
	end)

	local pickerCard = UIThemeV3.createCardBox(pickerScrim, {
		name = "ParentPickerCard",
		position = UDim2.fromScale(0.5, 0.5),
		size = UDim2.new(0.88, 0, 0.86, 0),
		cornerRadius = 16,
		zIndex = 38,
		bgColor = C.IVORY_BOX,
	})
	pickerCard.ClipsDescendants = true
	local pCardCons = Instance.new("UISizeConstraint")
	pCardCons.MinSize = Vector2.new(310, 280)
	pCardCons.MaxSize = Vector2.new(680, 460)
	pCardCons.Parent = pickerCard

	local pHeader = Instance.new("Frame")
	pHeader.Name = "PickerHeader"
	pHeader.Size = UDim2.new(1, 0, 0, 52)
	pHeader.BackgroundTransparency = 1
	pHeader.BorderSizePixel = 0
	pHeader.ZIndex = 39
	pHeader.Parent = pickerCard

	local pDivider = Instance.new("Frame")
	pDivider.AnchorPoint = Vector2.new(0, 1)
	pDivider.Position = UDim2.fromScale(0, 1)
	pDivider.Size = UDim2.new(1, 0, 0, 2)
	pDivider.BackgroundColor3 = C.INK
	pDivider.BackgroundTransparency = 0.82
	pDivider.BorderSizePixel = 0
	pDivider.ZIndex = 40
	pDivider.Parent = pHeader

	local pTitle = Instance.new("TextLabel")
	pTitle.Name = "PickerTitle"
	pTitle.Position = UDim2.new(0, 16, 0, 0)
	pTitle.Size = UDim2.new(1, -220, 1, 0)
	pTitle.BackgroundTransparency = 1
	pTitle.Font = UIThemeV3.FONTS.DISPLAY
	pTitle.Text = "Parent A"
	pTitle.TextColor3 = C.INK
	pTitle.TextSize = 22
	pTitle.TextXAlignment = Enum.TextXAlignment.Left
	pTitle.ZIndex = 40
	pTitle.Parent = pHeader

	local clearSlotHandle = UIThemeV3.createButton(pHeader, {
		name = "ClearSlotButton",
		text = "Retirer",
		style = "ivory",
		size = UDim2.fromOffset(84, 38),
		position = UDim2.new(1, -116, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		textSize = 14,
		cornerRadius = 10,
		zIndex = 41,
		useDisplayFont = false,
		onActivated = function()
			if self.pickerTarget == "A" then
				self.parentIdA = nil
			elseif self.pickerTarget == "B" then
				self.parentIdB = nil
			end
			self.stabilizedTrait = nil
			self.confirmStep = false
			self.currentPreview = nil
			self.previewLoading = false
			self.previewContextKey = ""
			self:_closeParentPicker()
			self:_refreshAll()
		end,
	})

	UIThemeV3.createButton(pHeader, {
		name = "ClosePickerButton",
		text = "Retour",
		style = "blue",
		size = UDim2.fromOffset(96, 38),
		position = UDim2.new(1, -12, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		textSize = 15,
		cornerRadius = 10,
		zIndex = 41,
		useDisplayFont = true,
		onActivated = function()
			self:_closeParentPicker()
		end,
	})

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "CreatureGridScroll"
	gridScroll.Position = UDim2.new(0, 0, 0, 52)
	gridScroll.Size = UDim2.new(1, 0, 1, -52)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.ScrollBarThickness = 5
	gridScroll.ScrollBarImageColor3 = C.INK
	gridScroll.ScrollBarImageTransparency = 0.55
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.ZIndex = 39
	gridScroll.Parent = pickerCard

	local gPad = Instance.new("UIPadding")
	gPad.PaddingLeft = UDim.new(0, 12)
	gPad.PaddingRight = UDim.new(0, 12)
	gPad.PaddingTop = UDim.new(0, 10)
	gPad.PaddingBottom = UDim.new(0, 12)
	gPad.Parent = gridScroll

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.25, -8, 0, 118)
	gridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = gridScroll

	local function updateGridColumns()
		local w = gridScroll.AbsoluteSize.X
		if w >= 520 then
			gridLayout.CellSize = UDim2.new(0.25, -8, 0, 118)
		elseif w >= 360 then
			gridLayout.CellSize = UDim2.new(1 / 3, -7, 0, 114)
		else
			gridLayout.CellSize = UDim2.new(0.5, -6, 0, 110)
		end
	end
	gridScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateGridColumns)
	updateGridColumns()

	self.overlay = overlay
	self.weatherPill = weatherPill
	self.weatherPillLbl = weatherPillLbl
	self.slotABtn = slotA
	self.slotAStroke = slotAStroke
	self.slotBBtn = slotB
	self.slotBStroke = slotBStroke
	self.resultSlot = resultSlot
	self.statusPill = statusPill
	self.statusPillLbl = statusPillLbl
	self.normalRow = normalRow
	self.detailsHandle = detailsHandle
	self.fuseHandle = fuseHandle
	self.confirmRow = confirmRow
	self.confirmHandle = confirmHandle
	self.drawerScrim = drawerScrim
	self.drawerScroll = drawerScroll
	self.pickerScrim = pickerScrim
	self.pickerTitle = pTitle
	self.clearSlotHandle = clearSlotHandle
	self.gridScroll = gridScroll
end

----------------------------------------------------------------------
-- Cycle de vie (open / close / updateState / anti-race condition)
----------------------------------------------------------------------

function LabUI.isOpen(self: any): boolean
	return self.isVisible
end

function LabUI.open(self: any, state: any, preselectAId: string?, preselectBId: string?)
	self.state = state
	self.confirmStep = false
	self.detailsOpen = false
	self.pickerTarget = nil
	self.drawerScrim.Visible = false
	self.pickerScrim.Visible = false
	self.busy = false

	self.parentIdA = preselectAId
	self.parentIdB = preselectBId
	self.stabilizedTrait = nil
	self.currentPreview = nil
	self.previewContextKey = ""

	self:_validateSelection()

	local wasOpen = self.isVisible
	self.isVisible = true
	self.overlay.Visible = true
	if not wasOpen and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(true)
	end

	self.lastGridSig = ""
	self.lastSlotsSig = ""
	self:_refreshAll()

	if self.parentIdA and self.parentIdB then
		self:_requestPreview()
	end
end

function LabUI.close(self: any)
	local wasOpen = self.isVisible
	self.isVisible = false
	self.overlay.Visible = false
	self.detailsOpen = false
	self.pickerTarget = nil
	self.drawerScrim.Visible = false
	self.pickerScrim.Visible = false
	self.confirmStep = false
	self.previewSeq += 1
	self.previewLoading = false

	-- Liberer tous les ViewportFrame / cameras a la fermeture (zero fuite memoire)
	self:_clearChildrenExceptKeep(self.slotABtn)
	self:_clearChildrenExceptKeep(self.slotBBtn)
	self:_clearChildrenExceptKeep(self.resultSlot)
	self:_clearChildrenExceptKeep(self.gridScroll)
	self:_clearChildrenExceptKeep(self.drawerScroll)
	self.lastSlotsSig = ""
	self.lastGridSig = ""

	if wasOpen then
		if self.callbacks.onModalVisibilityChanged then
			self.callbacks.onModalVisibilityChanged(false)
		end
		if self.callbacks.onClosed then
			self.callbacks.onClosed()
		end
	end
end

function LabUI.updateState(self: any, state: any)
	self.state = state
	if not self.isVisible then
		return
	end

	local prevA = self.parentIdA
	local prevB = self.parentIdB
	self:_validateSelection()

	local newCtxKey = self:_computeContextKey()
	local contextChanged = (newCtxKey ~= self.previewContextKey)
	local selectionChanged = (self.parentIdA ~= prevA) or (self.parentIdB ~= prevB)

	local preview = self.currentPreview
	local priceReached = preview and preview.canAffordStabilization == false
		and BigInt.gte(parseBig(state.profile.coins), parseBig(preview.stabilizationCost))
	if contextChanged or selectionChanged or priceReached then
		if self.confirmStep then
			self.confirmStep = false
			self:_notifyToast("Les conditions ont changé : vérifie l'aperçu avant de confirmer.", C.CTA_BOT)
		end
		self.currentPreview = nil
		self:_refreshAll()
		if self.parentIdA and self.parentIdB then
			self:_requestPreview()
		end
	else
		self:_refreshHeaderContext()
		self:_renderStatusPill()
		self:_renderActionBar()
		if self.pickerTarget ~= nil then
			self:_refreshPickerGridIfNeeded()
		end
	end
end

function LabUI._findCreature(self: any, id: string?): any?
	if not id or not self.state or not self.state.profile then
		return nil
	end
	for _, c in ipairs((self.state.profile.creatures or {}) :: { any }) do
		if c.id == id then
			return c
		end
	end
	return nil
end

function LabUI._makeCreatureSnapshot(self: any, c: any): any
	return {
		id = c.id,
		speciesId = c.speciesId,
		mutations = table.clone(c.mutations or {}),
		size = c.size or "Normal",
		generation = tonumber(c.generation) or 1,
		slotIndex = c.slotIndex,
		locked = c.locked == true,
	}
end

function LabUI._validateSelection(self: any)
	if self.parentIdA then
		local cA = self:_findCreature(self.parentIdA)
		if not cA or cA.locked == true then
			self.parentIdA = nil
			self.stabilizedTrait = nil
			self.currentPreview = nil
			self.confirmStep = false
		end
	end
	if self.parentIdB then
		local cB = self:_findCreature(self.parentIdB)
		if not cB or cB.locked == true or self.parentIdB == self.parentIdA then
			self.parentIdB = nil
			self.stabilizedTrait = nil
			self.currentPreview = nil
			self.confirmStep = false
		end
	end
	if not self.parentIdA or not self.parentIdB then
		self.stabilizedTrait = nil
	end
end

function LabUI._computeContextKey(self: any): string
	local profile: any = if self.state then self.state.profile else nil
	local upgrades: any = if profile and profile.upgrades then profile.upgrades else {}
	local tutorial: any = if profile and profile.tutorial then profile.tutorial else {}
	local cA = self:_findCreature(self.parentIdA)
	local cB = self:_findCreature(self.parentIdB)

	local function descParent(c: any?): string
		if not c then
			return "-"
		end
		return table.concat({
			tostring(c.id),
			tostring(c.speciesId),
			tostring(c.size or "Normal"),
			tostring(c.generation or 1),
			tostring(c.locked == true),
			tostring(c.slotIndex or "bag"),
			table.concat(Genetics.sortMutations(c.mutations), ","),
		}, ":")
	end

	return table.concat({
		descParent(cA),
		descParent(cB),
		tostring(self.stabilizedTrait or ""),
		tostring(if self.state then self.state.effectiveWeather else "clear"),
		tostring(if self.state then self.state.myArcActive == true else false),
		tostring(upgrades.incubatorLevel or 1),
		tostring(upgrades.dualMutationZone == true),
		tostring(upgrades.traitStabilizer == true),
		tostring(upgrades.stabilizerTier or 0),
		tostring(upgrades.dualClimateIncubator == true),
		tostring(tutorial.firstFusionDone == true),
	}, "|")
end

function LabUI._computePreviewSignature(self: any, pv: any?): string
	if not pv or pv.errorMessage then
		return "ERR"
	end
	local parts: { string } = {
		tostring(pv.canFuse),
		tostring(pv.canAffordStabilization),
		tostring(pv.stabilizationCost or "0"),
		tostring(pv.isFirstFusionGuaranteed == true),
		tostring(pv.weather or "clear"),
		tostring(pv.arcCharged == true),
	}
	for _, sp in ipairs((pv.speciesOutcomes or pv.species or {}) :: { any }) do
		table.insert(parts, tostring(sp.speciesId) .. "=" .. tostring(sp.weightBps or sp.pct))
	end
	for _, mo in ipairs((pv.mutationOutcomes or pv.mutations or {}) :: { any }) do
		table.insert(parts, tostring(mo.mutationId) .. "=" .. tostring(mo.weightBps or mo.pct))
	end
	return table.concat(parts, ";")
end

----------------------------------------------------------------------
-- Previsualisation serveur (RF_PreviewFusion) avec protection previewSeq
----------------------------------------------------------------------

function LabUI._requestPreview(self: any)
	if not self.parentIdA or not self.parentIdB then
		self.previewSeq += 1
		self.previewLoading = false
		self.currentPreview = nil
		self.previewContextKey = self:_computeContextKey()
		self:_renderResultSlot()
		self:_renderStatusPill()
		self:_renderActionBar()
		return
	end

	self.previewSeq += 1
	local seq = self.previewSeq
	local idA = self.parentIdA
	local idB = self.parentIdB
	local stab = self.stabilizedTrait
	local prevSig = self:_computePreviewSignature(self.currentPreview)

	self.previewLoading = true
	self.confirmStep = false
	self.previewContextKey = self:_computeContextKey()
	self:_renderResultSlot()
	self:_renderStatusPill()
	self:_renderActionBar()

	task.spawn(function()
		local resp = self.callbacks.onPreviewFusion(idA, idB, stab)
		if seq ~= self.previewSeq or not self.isVisible then
			return
		end
		if self.parentIdA ~= idA or self.parentIdB ~= idB or self.stabilizedTrait ~= stab then
			return
		end

		self.previewLoading = false
		if resp and resp.ok and resp.data then
			-- Depliage obligatoire de resp.data.preview (compatibilite HatchFusionService & verify_game_logic.py)
			local pv: any = if type(resp.data.preview) == "table"
				then table.clone(resp.data.preview)
				else table.clone(resp.data)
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
			self.currentPreview = {
				errorMessage = "Réessaie la sélection.",
			}
		end

		local nextSig = self:_computePreviewSignature(self.currentPreview)
		if nextSig ~= prevSig then
			self.confirmStep = false
		end

		self:_renderResultSlot()
		self:_renderStatusPill()
		self:_renderActionBar()
		if self.detailsOpen then
			self:_renderDetailsDrawer()
		end
	end)
end

----------------------------------------------------------------------
-- Verification d'eligibilite, perte d'arc & variation de revenu
----------------------------------------------------------------------

function LabUI._canAffordStabilization(self: any, pv: any?): boolean
	if not pv then
		return false
	end
	if pv.canAffordStabilization == false then
		return false
	end
	local stabCostBi = parseBig(pv.stabilizationCost or "0")
	if BigInt.isZero(stabCostBi) then
		return true
	end
	local balBi = parseBig(if self.state and self.state.profile then self.state.profile.coins else "0")
	return BigInt.gte(balBi, stabCostBi)
end

function LabUI._canEnterConfirm(self: any): boolean
	if self.busy or self.previewLoading then
		return false
	end
	if not self.parentIdA or not self.parentIdB then
		return false
	end
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)
	if not pA or not pB or pA.locked == true or pB.locked == true then
		return false
	end
	local pv = self.currentPreview
	if not pv or pv.errorMessage then
		return false
	end
	if pv.canFuse == false then
		return false
	end
	if not self:_canAffordStabilization(pv) then
		return false
	end
	return true
end

function LabUI._willBreakActiveArc(self: any): boolean
	if not self.state or self.state.myArcActive ~= true or not self.state.profile then
		return false
	end
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)
	if not pA or not pB then
		return false
	end
	local function isPlacedConductive(c: any): boolean
		if c.slotIndex == nil then
			return false
		end
		local sp = GameConfig.SPECIES[c.speciesId]
		return sp ~= nil and sp.isConductive == true
	end
	local removedCond = (if isPlacedConductive(pA) then 1 else 0) + (if isPlacedConductive(pB) then 1 else 0)
	if removedCond == 0 then
		return false
	end
	local totalPlacedCond = 0
	for _, cr in ipairs(self.state.profile.creatures or {}) do
		if isPlacedConductive(cr) then
			totalPlacedCond += 1
		end
	end
	return (totalPlacedCond - removedCond) < 2
end

function LabUI._computeParentsPlotIncomeBi(self: any): any
	local profile = if self.state then self.state.profile else nil
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)
	local sum = BigInt.zero()
	if pA and pA.slotIndex ~= nil then
		sum = BigInt.add(sum, Genetics.computeCreatureIncomePerSec(pA, profile, nil))
	end
	if pB and pB.slotIndex ~= nil then
		sum = BigInt.add(sum, Genetics.computeCreatureIncomePerSec(pB, profile, nil))
	end
	return sum
end

----------------------------------------------------------------------
-- Rendu de l'ecran principal (Boite recette + Pilule statut + Actions)
----------------------------------------------------------------------

function LabUI._clearChildrenExceptKeep(self: any, container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if
			not child:IsA("UIListLayout")
			and not child:IsA("UIGridLayout")
			and not child:IsA("UIPadding")
			and not child:IsA("UICorner")
			and not child:IsA("UIStroke")
			and not child:IsA("UIGradient")
		then
			child:Destroy()
		end
	end
end

function LabUI._refreshHeaderContext(self: any)
	local weather = tostring(if self.state then self.state.effectiveWeather else "clear")
	local arcActive = self.state ~= nil and self.state.myArcActive == true
	if arcActive then
		self.weatherPillLbl.Text = "⚡ Arc conducteur actif"
		self.weatherPillLbl.TextColor3 = C.CTA_TOP
		self.weatherPill.Visible = true
	elseif weather ~= "clear" then
		local wDef = GameConfig.WEATHER[weather]
		self.weatherPillLbl.Text = if wDef then wDef.nameFr else weather
		self.weatherPillLbl.TextColor3 = C.WHITE
		self.weatherPill.Visible = true
	else
		self.weatherPill.Visible = false
	end
end

function LabUI._renderParentSlot(self: any, btn: TextButton, stroke: UIStroke, creature: any?, slotLabel: string, accentColor: Color3)
	self:_clearChildrenExceptKeep(btn)
	if not creature then
		stroke.Color = C.INK
		stroke.Thickness = 2
		stroke.Transparency = 0.45
		btn.BackgroundColor3 = C.IVORY_SOFT

		local plus = Instance.new("TextLabel")
		plus.AnchorPoint = Vector2.new(0.5, 0.5)
		plus.Position = UDim2.fromScale(0.5, 0.40)
		plus.Size = UDim2.fromOffset(34, 34)
		plus.BackgroundTransparency = 1
		plus.Font = UIThemeV3.FONTS.DISPLAY
		plus.Text = "+"
		plus.TextColor3 = C.INK
		plus.TextSize = 30
		plus.ZIndex = btn.ZIndex + 1
		plus.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.AnchorPoint = Vector2.new(0.5, 1)
		lbl.Position = UDim2.new(0.5, 0, 1, -10)
		lbl.Size = UDim2.new(1, -8, 0, 20)
		lbl.BackgroundTransparency = 1
		lbl.Font = UIThemeV3.FONTS.UI
		lbl.Text = slotLabel
		lbl.TextColor3 = C.INK
		lbl.TextSize = 13
		lbl.ZIndex = btn.ZIndex + 1
		lbl.Parent = btn
		return
	end

	stroke.Color = accentColor
	stroke.Thickness = 2.4
	stroke.Transparency = 0
	btn.BackgroundColor3 = if slotLabel == "Choisir A" then hex("D2F5FF") else hex("FFE7BB")

	local spDef = GameConfig.SPECIES[creature.speciesId]
	local nameFr = if spDef then spDef.nameFr else tostring(creature.speciesId)

	PortraitReveal.createCreaturePortrait(btn, {
		speciesId = tostring(creature.speciesId),
		mutations = creature.mutations or {},
		size = tostring(creature.size or "Normal"),
		transparentBg = true,
		uniformGridScale = true,
		sizeUdim = UDim2.new(1, -6, 1, -24),
		position = UDim2.new(0, 3, 0, 2),
		zIndex = btn.ZIndex + 1,
		yawDeg = if slotLabel == "Choisir A" then 20 else -20,
	})

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "ParentName"
	nameLbl.AnchorPoint = Vector2.new(0, 1)
	nameLbl.Position = UDim2.new(0, 4, 1, -3)
	nameLbl.Size = UDim2.new(1, -8, 0, 18)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = UIThemeV3.FONTS.DISPLAY
	nameLbl.Text = nameFr
	nameLbl.TextColor3 = C.INK
	nameLbl.TextSize = 15
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.ZIndex = btn.ZIndex + 2
	nameLbl.Parent = btn
end

function LabUI._renderParentSlotsIfNeeded(self: any)
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)
	local sig = table.concat({
		if pA then (pA.id .. ":" .. table.concat(pA.mutations or {}, ",") .. ":" .. tostring(pA.size)) else "-",
		if pB then (pB.id .. ":" .. table.concat(pB.mutations or {}, ",") .. ":" .. tostring(pB.size)) else "-",
	}, "|")
	if sig == self.lastSlotsSig then
		return
	end
	self.lastSlotsSig = sig

	self:_renderParentSlot(self.slotABtn, self.slotAStroke, pA, "Choisir A", C.BLUE_BTN_BOT)
	self:_renderParentSlot(self.slotBBtn, self.slotBStroke, pB, "Choisir B", C.INK)
end

function LabUI._renderResultSlot(self: any)
	self:_clearChildrenExceptKeep(self.resultSlot)
	local pv = self.currentPreview

	if not self.parentIdA or not self.parentIdB or not pv or pv.errorMessage then
		local q = Instance.new("TextLabel")
		q.Size = UDim2.fromScale(1, 1)
		q.BackgroundTransparency = 1
		q.Font = UIThemeV3.FONTS.DISPLAY
		q.Text = if self.previewLoading then "..." else "?"
		q.TextColor3 = C.INK
		q.TextTransparency = 0.35
		q.TextSize = 36
		q.ZIndex = self.resultSlot.ZIndex + 1
		q.Parent = self.resultSlot
		return
	end

	local outcomes = pv.speciesOutcomes or pv.species or {}
	local mainOut = outcomes[1]
	if not mainOut then
		return
	end

	local discovered = (self.state and self.state.profile and self.state.profile.codex and self.state.profile.codex.discoveredSpecies) or {}
	local isUnknown = (mainOut.isUnknownSilhouette == true) or (discovered[mainOut.speciesId] == nil)
	local spDef = GameConfig.SPECIES[mainOut.speciesId]

	PortraitReveal.createCreaturePortrait(self.resultSlot, {
		speciesId = tostring(mainOut.speciesId),
		mutations = {},
		size = "Normal",
		silhouette = isUnknown,
		transparentBg = true,
		uniformGridScale = true,
		sizeUdim = UDim2.new(1, 0, 1, if isUnknown then -4 else -22),
		position = UDim2.new(0, 0, 0, 0),
		zIndex = self.resultSlot.ZIndex + 1,
		yawDeg = -22,
	})

	if isUnknown then
		-- '?' blanc detoure superpose au centre de la silhouette 3D (fidele a Planche.png cadre 3)
		UIThemeV3.createOutlinedTitle(
			self.resultSlot,
			"?",
			34,
			UDim2.fromScale(0.5, 0.54),
			self.resultSlot.ZIndex + 3,
			"UnknownQuestionMark"
		)
	else
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "ResultSpeciesName"
		nameLbl.AnchorPoint = Vector2.new(0, 1)
		nameLbl.Position = UDim2.new(0, 2, 1, -2)
		nameLbl.Size = UDim2.new(1, -4, 0, 18)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UIThemeV3.FONTS.DISPLAY
		nameLbl.Text = if spDef then spDef.nameFr else tostring(mainOut.speciesId)
		nameLbl.TextColor3 = C.INK
		nameLbl.TextSize = 15
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.ZIndex = self.resultSlot.ZIndex + 3
		nameLbl.Parent = self.resultSlot
	end

	-- Pastille taux discret en haut a droite (ex. 100 % / 80 %)
	local pctBadge = Instance.new("TextLabel")
	pctBadge.Name = "PrimaryChancePill"
	pctBadge.AnchorPoint = Vector2.new(1, 0)
	pctBadge.Position = UDim2.new(1, -2, 0, 2)
	pctBadge.Size = UDim2.new(0, 0, 0, 20)
	pctBadge.AutomaticSize = Enum.AutomaticSize.X
	pctBadge.BackgroundColor3 = if pv.isFirstFusionGuaranteed == true then C.MINT else C.CTA_TOP
	pctBadge.BorderSizePixel = 0
	pctBadge.Font = UIThemeV3.FONTS.UI
	pctBadge.Text = formatPct(mainOut)
	pctBadge.TextColor3 = C.INK
	pctBadge.TextSize = 12
	pctBadge.ZIndex = self.resultSlot.ZIndex + 4
	pctBadge.Parent = self.resultSlot
	UIThemeV3.addCorner(pctBadge, 10)
	UIThemeV3.addBorderStroke(pctBadge, C.INK, 1.6, 0)
	local pbPad = Instance.new("UIPadding")
	pbPad.PaddingLeft = UDim.new(0, 6)
	pbPad.PaddingRight = UDim.new(0, 6)
	pbPad.Parent = pctBadge
end

function LabUI._renderStatusPill(self: any)
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)

	if not pA or not pB then
		self.statusPillLbl.Text = if not pA and not pB then "Choisis deux parents" else "Choisis un 2e parent"
		self.statusPillLbl.TextColor3 = C.WHITE
		return
	end

	if self.previewLoading or not self.currentPreview then
		self.statusPillLbl.Text = "Calcul des chances..."
		self.statusPillLbl.TextColor3 = C.WHITE
		return
	end

	local pv = self.currentPreview
	if pv.errorMessage then
		self.statusPillLbl.Text = "Aperçu indisponible : " .. tostring(pv.errorMessage)
		self.statusPillLbl.TextColor3 = C.CLOSE_CORAL
		return
	end

	-- Mode confirmation : nommer explicitement les deux individus qui disparaitront
	if self.confirmStep then
		local descA = describeIndividual(pA, pB)
		local descB = describeIndividual(pB, pA)
		local msg = string.format("%s et %s disparaîtront", descA, descB)
		if (pA.level or 1) > 1 or (pB.level or 1) > 1 then
			msg ..= " · Bébé niv. 1"
		end
		if self:_willBreakActiveArc() then
			msg ..= " · Arc perdu"
			self.statusPillLbl.TextColor3 = C.CTA_TOP
		else
			local parentsPlotBi = self:_computeParentsPlotIncomeBi()
			local avgBi = parseBig(pv.incomeAvg or pv.incomeMin or "0")
			if not BigInt.isZero(parentsPlotBi) and BigInt.lt(avgBi, parentsPlotBi) then
				msg ..= " · Gain estimé en baisse"
				self.statusPillLbl.TextColor3 = C.CTA_TOP
			else
				self.statusPillLbl.TextColor3 = C.WHITE
			end
		end
		self.statusPillLbl.Text = msg
		return
	end

	-- Mode normal : alertes prioritaires ou resume 1 ligne ultra-lisible
	if pv.lockWarning then
		self.statusPillLbl.Text = tostring(pv.lockWarning or "Déverrouille le parent dans le sac.")
		self.statusPillLbl.TextColor3 = C.CTA_TOP
		return
	end

	if not self:_canAffordStabilization(pv) then
		local stabCostBi = parseBig(pv.stabilizationCost or "0")
		self.statusPillLbl.Text = "Stabilisateur · " .. BigInt.formatCompactCeil(stabCostBi)
		self.statusPillLbl.TextColor3 = C.CLOSE_CORAL
		return
	end

	if self:_willBreakActiveArc() then
		self.statusPillLbl.Text = "2 parents consommés · Arc perdu"
		self.statusPillLbl.TextColor3 = C.CTA_TOP
		return
	end

	if self.stabilizedTrait ~= nil then
		local mDef = GameConfig.MUTATIONS[self.stabilizedTrait]
		local traitName = if mDef then mDef.nameFr elseif self.stabilizedTrait == "Titanic" then "Titanesque" else tostring(self.stabilizedTrait)
		local stabCostBi = parseBig(pv.stabilizationCost or "0")
		self.statusPillLbl.Text = string.format(
			"2 parents consommés · Stabilisé : %s (%s)",
			traitName,
			BigInt.formatCompactCeil(stabCostBi)
		)
		self.statusPillLbl.TextColor3 = C.MINT
		return
	end

	self.statusPillLbl.Text = "Les deux parents disparaîtront"
	self.statusPillLbl.TextColor3 = C.WHITE
end

function LabUI._renderActionBar(self: any)
	local canFuse = self:_canEnterConfirm()
	local hasValidPreview = (self.currentPreview ~= nil and not self.currentPreview.errorMessage and not self.previewLoading)

	if self.confirmStep and canFuse then
		self.normalRow.Visible = false
		self.confirmRow.Visible = true
		self.confirmHandle.setText(if self.busy then "Fusion..." else "Confirmer")
		self.confirmHandle.setEnabled(not self.busy)
	else
		if self.confirmStep and not canFuse then
			self.confirmStep = false
		end
		self.confirmRow.Visible = false
		self.normalRow.Visible = true

		self.detailsHandle.setStyle("ivory")
		self.detailsHandle.setEnabled(hasValidPreview and not self.busy)

		self.fuseHandle.setStyle("cta")
		self.fuseHandle.setEnabled(canFuse)
		if canFuse then
			self.fuseHandle.setText("Fusionner")
		elseif self.previewLoading then
			self.fuseHandle.setText("Calcul...")
		elseif self.currentPreview and not self:_canAffordStabilization(self.currentPreview) then
			self.fuseHandle.setText("Solde insuff.")
		else
			self.fuseHandle.setText("Fusionner")
		end
	end
end

----------------------------------------------------------------------
-- Sous-overlay Selecteur de Parent (seule la grille de tuiles defile)
----------------------------------------------------------------------

function LabUI._openParentPicker(self: any, targetSlot: string)
	self.pickerTarget = targetSlot
	self.pickerTitle.Text = if targetSlot == "A" then "Parent A" else "Parent B"
	local currentSelected = if targetSlot == "A" then self.parentIdA else self.parentIdB
	self.clearSlotHandle.root.Visible = (currentSelected ~= nil)
	self.pickerScrim.Visible = true
	self.lastGridSig = ""
	self:_refreshPickerGridIfNeeded()
end

function LabUI._closeParentPicker(self: any)
	self.pickerTarget = nil
	self.pickerScrim.Visible = false
	self:_clearChildrenExceptKeep(self.gridScroll)
	self.lastGridSig = ""
end

function LabUI._computeGridSignature(self: any, creatures: { any }): string
	local parts: { string } = {
		tostring(self.pickerTarget or ""),
		tostring(self.parentIdA or ""),
		tostring(self.parentIdB or ""),
	}
	for _, c in ipairs(creatures) do
		table.insert(parts, table.concat({
			tostring(c.id),
			tostring(c.speciesId),
			tostring(c.size or "Normal"),
			tostring(c.generation or 1),
			tostring(c.locked == true),
			tostring(c.slotIndex or ""),
			table.concat(Genetics.sortMutations(c.mutations), ","),
		}, ":"))
	end
	return table.concat(parts, ";")
end

function LabUI._refreshPickerGridIfNeeded(self: any)
	if not self.pickerTarget then
		return
	end
	local creatures: { any } = (self.state and self.state.profile and self.state.profile.creatures) or {}
	local sig = self:_computeGridSignature(creatures)
	if sig == self.lastGridSig then
		return
	end
	self.lastGridSig = sig

	self:_clearChildrenExceptKeep(self.gridScroll)

	if #creatures == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 48)
		empty.BackgroundTransparency = 1
		empty.Font = UIThemeV3.FONTS.UI
		empty.Text = "Fais éclore un œuf."
		empty.TextColor3 = C.INK
		empty.TextSize = 14
		empty.TextWrapped = true
		empty.ZIndex = 40
		empty.Parent = self.gridScroll
		return
	end

	local profile = if self.state then self.state.profile else nil
	local activeSlotId = if self.pickerTarget == "A" then self.parentIdA else self.parentIdB
	local otherSlotId = if self.pickerTarget == "A" then self.parentIdB else self.parentIdA

	for idx, c in ipairs(creatures) do
		local isSelectedHere = (activeSlotId == c.id)
		local isOtherParent = (otherSlotId == c.id)
		local isLocked = (c.locked == true)
		local isBlocked = isLocked or isOtherParent

		local spDef = GameConfig.SPECIES[c.speciesId]
		local nameFr = if spDef then spDef.nameFr else tostring(c.speciesId)
		local incBi = Genetics.computeCreatureIncomePerSec(c, profile, nil)

		local tile = Instance.new("TextButton")
		tile.Name = "CreatureTile_" .. tostring(c.id)
		tile.LayoutOrder = idx
		tile.BackgroundColor3 = if isBlocked then C.DISABLED_BG else C.WHITE
		tile.BorderSizePixel = 0
		tile.AutoButtonColor = false
		tile.Text = ""
		tile.ZIndex = 40
		tile.Parent = self.gridScroll
		UIThemeV3.addCorner(tile, 12)
		UIThemeV3.addBorderStroke(tile, C.INK, if isSelectedHere then 3 else 2, if isBlocked then 0.35 else 0)

		if not isBlocked then
			if isSelectedHere then
				UIThemeV3.addGradient(tile, C.TILE_SEL_TOP, C.TILE_SEL_BOT, 90)
			else
				UIThemeV3.addGradient(tile, C.TILE_TOP, C.TILE_BOT, 90)
			end
		end

		PortraitReveal.createCreaturePortrait(tile, {
			speciesId = tostring(c.speciesId),
			mutations = c.mutations or {},
			size = tostring(c.size or "Normal"),
			transparentBg = true,
			uniformGridScale = true,
			sizeUdim = UDim2.new(1, -8, 1, -38),
			position = UDim2.new(0, 4, 0, 2),
			zIndex = 41,
			yawDeg = -22,
		})

		-- Cadenas sur favori protege
		if isLocked then
			local lockWrap = Instance.new("Frame")
			lockWrap.Name = "LockBadge"
			lockWrap.AnchorPoint = Vector2.new(1, 0)
			lockWrap.Position = UDim2.new(1, -5, 0, 5)
			lockWrap.Size = UDim2.fromOffset(24, 24)
			lockWrap.BackgroundColor3 = C.IVORY
			lockWrap.BorderSizePixel = 0
			lockWrap.ZIndex = 43
			lockWrap.Parent = tile
			UIThemeV3.addCorner(lockWrap, 7)
			UIThemeV3.addBorderStroke(lockWrap, C.INK, 1.5, 0)
			local icon = UIThemeV3.createPictogram(lockWrap, "lock", 16, 44)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
		elseif isOtherParent then
			local otherTag = Instance.new("TextLabel")
			otherTag.Name = "OtherParentTag"
			otherTag.AnchorPoint = Vector2.new(1, 0)
			otherTag.Position = UDim2.new(1, -5, 0, 5)
			otherTag.Size = UDim2.fromOffset(24, 20)
			otherTag.BackgroundColor3 = C.NOTICE_BG
			otherTag.BorderSizePixel = 0
			otherTag.Font = UIThemeV3.FONTS.UI
			otherTag.Text = if self.pickerTarget == "A" then "B" else "A"
			otherTag.TextColor3 = C.WHITE
			otherTag.TextSize = 12
			otherTag.ZIndex = 43
			otherTag.Parent = tile
			UIThemeV3.addCorner(otherTag, 6)
		elseif isSelectedHere then
			local curTag = Instance.new("TextLabel")
			curTag.Name = "SelectedTag"
			curTag.AnchorPoint = Vector2.new(1, 0)
			curTag.Position = UDim2.new(1, -5, 0, 5)
			curTag.Size = UDim2.fromOffset(24, 20)
			curTag.BackgroundColor3 = C.INK
			curTag.BorderSizePixel = 0
			curTag.Font = UIThemeV3.FONTS.UI
			curTag.Text = tostring(self.pickerTarget)
			curTag.TextColor3 = C.CTA_TOP
			curTag.TextSize = 12
			curTag.ZIndex = 43
			curTag.Parent = tile
			UIThemeV3.addCorner(curTag, 6)
		end

		local nameLbl = Instance.new("TextLabel")
		nameLbl.AnchorPoint = Vector2.new(0, 1)
		nameLbl.Position = UDim2.new(0, 4, 1, -18)
		nameLbl.Size = UDim2.new(1, -8, 0, 16)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UIThemeV3.FONTS.DISPLAY
		nameLbl.Text = nameFr
		nameLbl.TextColor3 = if isBlocked then C.DISABLED_INK else C.INK
		nameLbl.TextSize = 12
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.ZIndex = 42
		nameLbl.Parent = tile

		local incLbl = Instance.new("TextLabel")
		incLbl.AnchorPoint = Vector2.new(0, 1)
		incLbl.Position = UDim2.new(0, 4, 1, -3)
		incLbl.Size = UDim2.new(1, -8, 0, 14)
		incLbl.BackgroundTransparency = 1
		incLbl.Font = UIThemeV3.FONTS.UI
		incLbl.Text = if isLocked
			then "Protégé"
			elseif isOtherParent then "Déjà choisi"
			else (BigInt.formatCompactFloor(incBi) .. "/s")
		incLbl.TextColor3 = if isBlocked then C.DISABLED_INK else C.INK
		incLbl.TextSize = 11
		incLbl.TextTruncate = Enum.TextTruncate.AtEnd
		incLbl.ZIndex = 42
		incLbl.Parent = tile
		if not isLocked and not isBlocked then
			UIThemeV3.addCoin(incLbl, 13)
		end

		tile.Activated:Connect(function()
			if isLocked then
				self:_notifyToast("Favori protégé : retire le cadenas dans le Sac pour autoriser la fusion.", C.CTA_BOT)
				return
			end
			if isOtherParent then
				self:_notifyToast("Choisis deux créatures différentes.", C.CTA_BOT)
				return
			end
			if self.pickerTarget == "A" then
				self.parentIdA = c.id
			elseif self.pickerTarget == "B" then
				self.parentIdB = c.id
			end
			self.stabilizedTrait = nil
			self.confirmStep = false
			self.currentPreview = nil
			self.previewContextKey = ""
			self:_closeParentPicker()
			self:_refreshAll()
			if self.parentIdA and self.parentIdB then
				self:_requestPreview()
			end
		end)
	end
end

----------------------------------------------------------------------
-- Sous-overlay "Chances" (especes, tailles, mutations, stabilisateur post-Dc)
----------------------------------------------------------------------

function LabUI._closeDetailsDrawer(self: any)
	self.drawerScrim.Visible = false
	self:_clearChildrenExceptKeep(self.drawerScroll)
end

function LabUI._renderDetailsDrawer(self: any)
	local pv = self.currentPreview
	if not self.detailsOpen or not pv or pv.errorMessage then
		self:_closeDetailsDrawer()
		return
	end
	self.drawerScrim.Visible = true
	self:_clearChildrenExceptKeep(self.drawerScroll)

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function addSectionTitle(text: string)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 22)
		lbl.BackgroundTransparency = 1
		lbl.Font = UIThemeV3.FONTS.DISPLAY
		lbl.Text = text
		lbl.TextColor3 = C.INK
		lbl.TextSize = 16
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.LayoutOrder = nextOrder()
		lbl.ZIndex = 40
		lbl.Parent = self.drawerScroll
	end

	-- Bandeau 1re fusion garantie
	if pv.isFirstFusionGuaranteed == true then
		local b = Instance.new("TextLabel")
		b.Size = UDim2.new(1, 0, 0, 32)
		b.BackgroundColor3 = C.MINT
		b.BorderSizePixel = 0
		b.Font = UIThemeV3.FONTS.UI
		b.Text = "Premier hybride garanti"
		b.TextColor3 = C.INK
		b.TextSize = 13
		b.LayoutOrder = nextOrder()
		b.ZIndex = 40
		b.Parent = self.drawerScroll
		UIThemeV3.addCorner(b, 10)
		UIThemeV3.addBorderStroke(b, C.INK, 1.8, 0)
	end

	-- Bandeau meteo / arc conducteur
	if pv.arcCharged == true or (pv.weather and pv.weather ~= "clear") then
		local wDef = GameConfig.WEATHER[tostring(pv.weather or "clear")]
		local msg = if pv.arcCharged == true
			then "⚡ Arc conducteur actif : bonus Électrique appliqué sur cette fusion"
			else ("Météo active : " .. (if wDef then wDef.nameFr else tostring(pv.weather)))
		local ctx = Instance.new("TextLabel")
		ctx.Size = UDim2.new(1, 0, 0, 30)
		ctx.BackgroundColor3 = C.NOTICE_BG
		ctx.BorderSizePixel = 0
		ctx.Font = UIThemeV3.FONTS.UI
		ctx.Text = msg
		ctx.TextColor3 = if pv.arcCharged == true then C.CTA_TOP else C.WHITE
		ctx.TextSize = 13
		ctx.LayoutOrder = nextOrder()
		ctx.ZIndex = 40
		ctx.Parent = self.drawerScroll
		UIThemeV3.addCorner(ctx, 10)
		UIThemeV3.addBorderStroke(ctx, C.INK, 1.8, 0)
	end

	-- 1. Especes possibles (vrais taux meme si secretes)
	addSectionTitle("Résultat")
	local discovered: any = (
		self.state
		and self.state.profile
		and self.state.profile.codex
		and self.state.profile.codex.discoveredSpecies
	) or {}
	for _, entry in ipairs((pv.speciesOutcomes or pv.species or {}) :: { any }) do
		local isUnknown = (entry.isUnknownSilhouette == true) or (discovered[entry.speciesId] == nil)
		local spDef = GameConfig.SPECIES[entry.speciesId]

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 48)
		row.BackgroundColor3 = C.IVORY
		row.BorderSizePixel = 0
		row.LayoutOrder = nextOrder()
		row.ZIndex = 40
		row.Parent = self.drawerScroll
		UIThemeV3.addCorner(row, 10)
		UIThemeV3.addBorderStroke(row, C.INK, 1.8, 0)

		PortraitReveal.createCreaturePortrait(row, {
			speciesId = tostring(entry.speciesId),
			mutations = {},
			size = "Normal",
			silhouette = isUnknown,
			transparentBg = true,
			uniformGridScale = true,
			sizeUdim = UDim2.fromOffset(40, 40),
			position = UDim2.new(0, 6, 0.5, -20),
			zIndex = 41,
			yawDeg = -22,
		})

		local nLbl = Instance.new("TextLabel")
		nLbl.Position = UDim2.new(0, 52, 0, 0)
		nLbl.Size = UDim2.new(1, -128, 1, 0)
		nLbl.BackgroundTransparency = 1
		nLbl.Font = UIThemeV3.FONTS.UI
		nLbl.Text = if isUnknown then "Hybride inconnu" else (if spDef then spDef.nameFr else tostring(entry.speciesId))
		nLbl.TextColor3 = C.INK
		nLbl.TextSize = 14
		nLbl.TextXAlignment = Enum.TextXAlignment.Left
		nLbl.ZIndex = 41
		nLbl.Parent = row

		local pLbl = Instance.new("TextLabel")
		pLbl.AnchorPoint = Vector2.new(1, 0)
		pLbl.Position = UDim2.new(1, -12, 0, 0)
		pLbl.Size = UDim2.new(0, 68, 1, 0)
		pLbl.BackgroundTransparency = 1
		pLbl.Font = UIThemeV3.FONTS.DISPLAY
		pLbl.Text = formatPct(entry)
		pLbl.TextColor3 = C.INK
		pLbl.TextSize = 15
		pLbl.TextXAlignment = Enum.TextXAlignment.Right
		pLbl.ZIndex = 41
		pLbl.Parent = row
	end

	-- 2. Tailles possibles
	addSectionTitle("Taille")
	local szRow = Instance.new("Frame")
	szRow.Size = UDim2.new(1, 0, 0, 36)
	szRow.BackgroundTransparency = 1
	szRow.LayoutOrder = nextOrder()
	szRow.ZIndex = 40
	szRow.Parent = self.drawerScroll
	local szL = Instance.new("UIListLayout")
	szL.FillDirection = Enum.FillDirection.Horizontal
	szL.Padding = UDim.new(0, 6)
	szL.Parent = szRow

	for _, so in ipairs((pv.sizeOutcomes or pv.sizes or {}) :: { any }) do
		local szDef = GameConfig.SIZES[so.sizeId]
		local pill = Instance.new("TextLabel")
		pill.Size = UDim2.new(1 / 3, -4, 1, 0)
		pill.BackgroundColor3 = C.IVORY
		pill.BorderSizePixel = 0
		pill.Font = UIThemeV3.FONTS.UI
		pill.Text = string.format("%s : %s", if szDef then szDef.nameFr else tostring(so.sizeId), formatPct(so))
		pill.TextColor3 = C.INK
		pill.TextSize = 13
		pill.ZIndex = 41
		pill.Parent = szRow
		UIThemeV3.addCorner(pill, 10)
		UIThemeV3.addBorderStroke(pill, C.INK, 1.6, 0)
	end

	-- 3. Mutations independantes & heritage
	addSectionTitle("Mutations cumulables")
	for _, mo in ipairs((pv.mutationOutcomes or pv.mutations or {}) :: { any }) do
		local mDef = GameConfig.MUTATIONS[mo.mutationId]
		if mDef then
			local meta = MUTATION_META[mo.mutationId]
			local mRow = Instance.new("Frame")
			mRow.Size = UDim2.new(1, 0, 0, 34)
			mRow.BackgroundColor3 = C.IVORY
			mRow.BorderSizePixel = 0
			mRow.LayoutOrder = nextOrder()
			mRow.ZIndex = 40
			mRow.Parent = self.drawerScroll
			UIThemeV3.addCorner(mRow, 9)
			UIThemeV3.addBorderStroke(mRow, C.INK, 1.5, 0)

			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0, 0.5)
			dot.Position = UDim2.new(0, 10, 0.5, 0)
			dot.Size = UDim2.fromOffset(10, 10)
			dot.BackgroundColor3 = if meta then meta.dot else hex(mDef.colorHex)
			dot.BorderSizePixel = 0
			dot.ZIndex = 41
			dot.Parent = mRow
			UIThemeV3.addCorner(dot, 10)

			local mLbl = Instance.new("TextLabel")
			mLbl.Position = UDim2.new(0, 28, 0, 0)
			mLbl.Size = UDim2.new(1, -104, 1, 0)
			mLbl.BackgroundTransparency = 1
			mLbl.Font = UIThemeV3.FONTS.UI
			mLbl.Text = string.format(
				"%s %s ×%s · %s",
				if meta then meta.symbol else "•",
				mDef.nameFr,
				tostring(mDef.multNum/mDef.multDen):gsub("%.", ","),
				sourceLabelFr(mo.source)
			)
			mLbl.TextColor3 = C.INK
			mLbl.TextSize = 13
			mLbl.TextXAlignment = Enum.TextXAlignment.Left
			mLbl.ZIndex = 41
			mLbl.Parent = mRow

			local mpLbl = Instance.new("TextLabel")
			mpLbl.AnchorPoint = Vector2.new(1, 0)
			mpLbl.Position = UDim2.new(1, -12, 0, 0)
			mpLbl.Size = UDim2.new(0, 68, 1, 0)
			mpLbl.BackgroundTransparency = 1
			mpLbl.Font = UIThemeV3.FONTS.DISPLAY
			mpLbl.Text = formatPct(mo)
			mpLbl.TextColor3 = C.INK
			mpLbl.TextSize = 14
			mpLbl.TextXAlignment = Enum.TextXAlignment.Right
			mpLbl.ZIndex = 41
			mpLbl.Parent = mRow
		end
	end

	-- 4. Variation previsionnelle des revenus
	addSectionTitle("Revenu prévisionnel")
	local minBi = parseBig(pv.incomeMin or "0")
	local avgBi = parseBig(pv.incomeAvg or "0")
	local maxBi = parseBig(pv.incomeMax or "0")
	local parentsPlotBi = self:_computeParentsPlotIncomeBi()

	local deltaStr: string
	if BigInt.gte(avgBi, parentsPlotBi) then
		deltaStr = "+" .. BigInt.formatCompactFloor(BigInt.sub(avgBi, parentsPlotBi)) .. "/s"
	else
		deltaStr = "-" .. BigInt.formatCompactFloor(BigInt.sub(parentsPlotBi, avgBi)) .. "/s"
	end

	local incBox = Instance.new("TextLabel")
	incBox.Size = UDim2.new(1, 0, 0, 44)
	incBox.BackgroundColor3 = C.MINT
	incBox.BorderSizePixel = 0
	incBox.Font = UIThemeV3.FONTS.UI
	UIThemeV3.addCoin(incBox, 16)
	incBox.Text = string.format(
		"%s/s à %s/s  ·  Moyenne %s/s\nTerrain %s",
		BigInt.formatCompactFloor(minBi),
		BigInt.formatCompactFloor(maxBi),
		BigInt.formatCompactFloor(avgBi),
		deltaStr
	)
	incBox.TextColor3 = C.INK
	incBox.TextSize = 13
	incBox.TextWrapped = true
	incBox.LayoutOrder = nextOrder()
	incBox.ZIndex = 40
	incBox.Parent = self.drawerScroll
	UIThemeV3.addCorner(incBox, 10)
	UIThemeV3.addBorderStroke(incBox, C.INK, 1.6, 0)

	-- 5. Stabilisateur Genetique (Post-Dc si debloque et traits disponibles)
	local upgrades: any = if self.state and self.state.profile and self.state.profile.upgrades then self.state.profile.upgrades else {}
	if upgrades.traitStabilizer == true and pv.availableStabilizeTraits and #pv.availableStabilizeTraits > 0 then
		addSectionTitle("Stabiliser un trait")

		local stabGrid = Instance.new("Frame")
		stabGrid.Size = UDim2.new(1, 0, 0, 0)
		stabGrid.AutomaticSize = Enum.AutomaticSize.Y
		stabGrid.BackgroundTransparency = 1
		stabGrid.LayoutOrder = nextOrder()
		stabGrid.ZIndex = 40
		stabGrid.Parent = self.drawerScroll

		local sGrid = Instance.new("UIGridLayout")
		sGrid.CellSize = UDim2.new(1 / 3, -5, 0, 42)
		sGrid.CellPadding = UDim2.new(0, 6, 0, 6)
		sGrid.Parent = stabGrid

		local options: { { id: string?, label: string } } = { { id = nil, label = "Aucun (Gratuit)" } }
		for _, traitId in ipairs(pv.availableStabilizeTraits) do
			local traitStr = tostring(traitId)
			local mDef = GameConfig.MUTATIONS[traitStr]
			local lbl = if mDef then mDef.nameFr elseif traitStr == "Titanic" then "Titanesque" else traitStr
			table.insert(options, { id = traitStr :: string?, label = lbl })
		end

		for _, opt in ipairs(options) do
			local selected = (self.stabilizedTrait == opt.id)
			UIThemeV3.createButton(stabGrid, {
				name = "StabilizeOpt_" .. tostring(opt.id or "none"),
				text = opt.label,
				style = if selected then "cta" else "ivory",
				size = UDim2.fromScale(1, 1),
				textSize = 13,
				cornerRadius = 10,
				zIndex = 41,
				useDisplayFont = false,
				onActivated = function()
					if self.stabilizedTrait == opt.id then
						return
					end
					self.stabilizedTrait = opt.id
					self.confirmStep = false
					self:_requestPreview()
				end,
			})
		end

		if self.stabilizedTrait ~= nil then
			local stabCostBi = parseBig(pv.stabilizationCost or "0")
			local canAfford = self:_canAffordStabilization(pv)
			local costLbl = Instance.new("TextLabel")
			costLbl.Size = UDim2.new(1, 0, 0, 24)
			costLbl.BackgroundTransparency = 1
			costLbl.Font = UIThemeV3.FONTS.UI
			UIThemeV3.addCoin(costLbl, 15)
			costLbl.Text = string.format(
				"%s  ·  %s",
				BigInt.formatCompactCeil(stabCostBi),
				BigInt.formatExact(stabCostBi)
			)
			costLbl.TextColor3 = if canAfford then C.INK else C.CORAL_WARN
			costLbl.TextSize = 13
			costLbl.TextXAlignment = Enum.TextXAlignment.Left
			costLbl.LayoutOrder = nextOrder()
			costLbl.ZIndex = 40
			costLbl.Parent = self.drawerScroll
		end
	end
end

----------------------------------------------------------------------
-- Execution atomique de la fusion (RF_FuseCreatures)
----------------------------------------------------------------------

function LabUI._executeFusion(self: any)
	if self.busy or not self.parentIdA or not self.parentIdB then
		return
	end
	local pA = self:_findCreature(self.parentIdA)
	local pB = self:_findCreature(self.parentIdB)
	if not pA or not pB then
		self:_validateSelection()
		self:_refreshAll()
		return
	end

	-- Capturer les snapshots parents AVANT consommation serveur
	local parentASnapshot = self:_makeCreatureSnapshot(pA)
	local parentBSnapshot = self:_makeCreatureSnapshot(pB)
	local idA = self.parentIdA
	local idB = self.parentIdB
	local stab = self.stabilizedTrait

	self.busy = true
	self:_renderActionBar()

	task.spawn(function()
		local resp = self.callbacks.onFuseCreatures(idA, idB, stab)
		self.busy = false

		if resp and resp.ok and resp.data then
			self.parentIdA = nil
			self.parentIdB = nil
			self.stabilizedTrait = nil
			self.currentPreview = nil
			self.confirmStep = false
			self.detailsOpen = false
			self.pickerTarget = nil
			self.previewContextKey = ""
			self.lastSlotsSig = ""
			self.lastGridSig = ""

			-- Ferme le Labo avant la revelation afin que la suite rende la main proprement
			self:close()
			if self.callbacks.onFusionCompleted then
				self.callbacks.onFusionCompleted(resp, parentASnapshot, parentBSnapshot)
			end
		else
			self.confirmStep = false
			local errCode = if resp then tostring(resp.code) else "ERR_FUSION"
			local errFr = if errCode == "ERR_PARENT_LOCKED"
				then "Un parent est protégé (favori). Retire le cadenas dans le Sac."
				elseif errCode == "ERR_SAME_PARENT" then "Choisis deux créatures différentes."
				elseif errCode == "ERR_INSUFFICIENT_COINS" then "Solde insuffisant pour la stabilisation."
				elseif errCode == "ERR_STABILIZER_LOCKED" then "Débloque d'abord le Stabilisateur Génétique."
				elseif errCode == "ERR_BUSY" then "Une fusion est déjà en cours, patiente un instant."
				elseif errCode == "ERR_INTERNAL_ROLLBACK" then "Incident technique : tes parents et pièces ont été conservés."
				else ("Fusion refusée : " .. errCode)
			self:_notifyToast(errFr, C.CORAL_WARN)
			if self.isVisible then
				self:_refreshAll()
			end
		end
	end)
end

----------------------------------------------------------------------
-- Rafraichissement global
----------------------------------------------------------------------

function LabUI._refreshAll(self: any)
	self:_refreshHeaderContext()
	self:_renderParentSlotsIfNeeded()
	self:_renderResultSlot()
	self:_renderStatusPill()
	self:_renderActionBar()
	if self.pickerTarget ~= nil then
		self:_refreshPickerGridIfNeeded()
	end
	if self.detailsOpen then
		self:_renderDetailsDrawer()
	end
end

return LabUI
