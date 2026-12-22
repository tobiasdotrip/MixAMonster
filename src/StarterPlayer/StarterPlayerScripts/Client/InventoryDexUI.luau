--!strict
--[[
	InventoryDexUI.luau
	Écrans V3 Sac (06), Carnet / Recettes (07) et Voisins (MixAMonster V3 — Planche.png cadres 6 & 7) :
	- Voile translucide #0A294A, grand titre blanc détouré ("Sac" / "Carnet · X/12" / "Recettes · Y/6" /
	  "Voisins"), croix corail × haut-droite, bascule discrète haut-gauche (Sac / Carnet / Recettes / Voisins)
	- Vue "inventory" (Sac) : géométrie 2 zones (gauche 62 % grille 4 colonnes sur 667×375 avec tuiles
	  bleu ciel / jaune + contour blanc sélectionné, portraits 3D uniformes transparents, zéro bouton sur les
	  tuiles ; droite 35 % boîte ivoire #FDF9E8 avec grand portrait 3D respectant Tiny/Normal/Titanic,
	  Protéger / Protégé ✓ confirmé serveur, Placer / Socles avec prévisualisation Arc Conducteur et
	  remplacement explicite si terrain plein, Retirer, Au labo). Signature hash anti-reconstruction.
	- Vue "codex" (Carnet) : même géométrie 2 zones, grille 4×3 des 12 espèces (portraits 3D / silhouettes
	  3D sombres + ?), fiche ivoire à droite distinguant Possédé vs Déjà découvert, records,
	  mutations vues, lignée, indice sans jamais dévoiler une recette secrète, bouton d'action concret +
	  sous-vue Recettes (6 cartes V3 avec épinglage et action directe).
	- Vue "neighbors" & openNeighborInspection : réutilise la fiche droite en lecture seule avec Admirer
	  et Chez moi, état vide court si serveur solitaire.
	- Zéro code interne affiché et libération des ViewportFrame à la fermeture / changement de vue.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local CreatureVisuals = require(SharedFolder:WaitForChild("CreatureVisuals"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))
local Guidance = require(SharedFolder:WaitForChild("Guidance"))

local PortraitReveal = require(script.Parent:WaitForChild("PortraitReveal"))
local UIThemeV3 = require(script.Parent:WaitForChild("UIThemeV3"))

local LocalPlayer = Players.LocalPlayer
local C = UIThemeV3.COLORS
local F = UIThemeV3.FONTS

local InventoryDexUI = {}
InventoryDexUI.__index = InventoryDexUI

export type CodexActionPayload = {
	actionType: string,
	eggId: string?,
	parentAId: string?,
	parentBId: string?,
	parentA: string?,
	parentB: string?,
	focusCreatureId: string?,
	recipeId: string?,
}

export type InventoryDexCallbacks = {
	onToggleLock: (creatureId: string) -> (),
	onPlaceCreature: (creatureId: string, slotIndex: number?) -> (),
	onMoveCreatureSlot: (creatureId: string, targetSlot: number) -> (),
	onLevelUp:(string,number)->(),
	onSendToLab: ((creatureId: string) -> ())?,
	onSelectConductorPreview: ((creatureId: string?) -> ())?,
	onFollowCodexAction: ((action: CodexActionPayload) -> ())?,
	onPinRecipe: ((recipeId: string?) -> ())?,
	onInspectNeighbor: (targetUserId: number) -> { [string]: any }?,
	onVisitPlot: (plotIndex: number, targetUserId: number?) -> (),
	onReturnHome: (() -> ())?,
	onAdmireCreature: (creatureId: string?, plotIndex: number?) -> (),
	onToast: (msg: string, color: Color3?) -> (),
	onClosed: () -> (),
	onModalVisibilityChanged: ((isOpen: boolean) -> ())?,
}

local FILTER_CYCLE = { "ALL", "Golden", "Frozen", "Electric", "Galaxy", "Void" }
local SORT_CYCLE = { "income", "species", "generation", "mutations" }
local SORT_SHORT_LABELS: { [string]: string } = {
	income = "Revenu",
	species = "Espèce",
	generation = "Gén.",
	mutations = "Mut.",
}


local MUTATION_DOT_COLORS: { [string]: Color3 } = {
	Golden = Color3.fromHex("#F5B81D"),
	Frozen = Color3.fromHex("#39B8F2"),
	Electric = Color3.fromHex("#FFE14D"),
	Galaxy = Color3.fromHex("#965CF7"),
	Void = Color3.fromHex("#4B257A"),
}

local function clearChildren(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if
			not child:IsA("UIListLayout")
			and not child:IsA("UIGridLayout")
			and not child:IsA("UIPadding")
			and not child:IsA("UICorner")
			and not child:IsA("UIStroke")
			and not child:IsA("UISizeConstraint")
		then
			child:Destroy()
		end
	end
end

local function hasMutation(muts: { string }?, target: string): boolean
	if not muts then
		return false
	end
	for _, m in ipairs(muts) do
		if m == target then
			return true
		end
	end
	return false
end

local function cycleNext(list: { string }, current: string): string
	for idx, v in ipairs(list) do
		if v == current then
			return list[(idx % #list) + 1]
		end
	end
	return list[1]
end

local function getFilterShortLabel(filterId: string): string
	if filterId == "ALL" then
		return "Filtre · Tous"
	end
	local def = GameConfig.MUTATIONS[filterId]
	local nm = if def then def.nameFr else filterId
	if filterId == "Electric" then
		nm = "Élec."
	end
	return "Filtre · " .. nm
end

local function getCategoryLabel(cat: string): string
	if cat == "base" then
		return "Base"
	elseif cat == "hybrid_t1" then
		return "Hybride niv. 1"
	elseif cat == "hybrid_t2" then
		return "Hybride niv. 2"
	end
	return "Espèce"
end

local function createTransparentPortrait(
	parent: Instance,
	opts: {
		speciesId: string,
		mutations: { string }?,
		size: string?,
		silhouette: boolean?,
		uniformGridScale: boolean?,
		sizeUdim: UDim2,
		position: UDim2?,
		zIndex: number,
		spin: boolean?,
		yawDeg: number?,
	}
): ViewportFrame
	local vp = PortraitReveal.createCreaturePortrait(parent, {
		speciesId = opts.speciesId,
		mutations = opts.mutations,
		size = opts.size or "Normal",
		silhouette = opts.silhouette == true,
		transparentBg = true,
		uniformGridScale = opts.uniformGridScale == true,
		cornerRadius = 0,
		sizeUdim = opts.sizeUdim,
		position = opts.position or UDim2.fromScale(0, 0),
		zIndex = opts.zIndex,
		spin = opts.spin == true,
		yawDeg = opts.yawDeg,
	} :: any)
	vp.BackgroundTransparency = 1
	local st = vp:FindFirstChildOfClass("UIStroke")
	if st then
		st:Destroy()
	end
	local gr = vp:FindFirstChildOfClass("UIGradient")
	if gr then
		gr:Destroy()
	end
	return vp
end

-- Vérifie si placer la créature conductrice `creature` sur `candidateSlot` crée un Arc Conducteur
local function checkSlotArcPreview(
	creature: any,
	candidateSlot: number,
	slotOwnerMap: { [number]: any },
	eggs: {any}
): (boolean, boolean)
	local spDef = GameConfig.SPECIES[creature.speciesId]
	if not spDef or spDef.isConductive ~= true then
		return false, false
	end
	local posA = GameConfig.PLOT_SLOT_OFFSETS[candidateSlot]
	if not posA then
		return false, false
	end

	local hasArc = false
	local coversInc = false
	for otherSlot, otherCr in pairs(slotOwnerMap) do
		if otherSlot ~= candidateSlot and otherCr.id ~= creature.id then
			local otherSp = GameConfig.SPECIES[otherCr.speciesId]
			local posB = GameConfig.PLOT_SLOT_OFFSETS[otherSlot]
			if otherSp and otherSp.isConductive == true and posB then
				local maxDist = GameConfig.ARC_MAX_DISTANCE
				if creature.size == "Titanic" or otherCr.size == "Titanic" then
					maxDist += GameConfig.ARC_TITANIC_BONUS
				end
				if (posA - posB).Magnitude <= maxDist then
					hasArc = true
					local mid = (posA + posB) * 0.5
					for _,egg in eggs do
						local incPos = egg.slotIndex and GameConfig.PLOT_SLOT_OFFSETS[egg.slotIndex]
						if incPos and (mid - incPos).Magnitude <= GameConfig.ARC_EGG_RADIUS then
							coversInc = true
						end
					end
				end
			end
		end
	end
	return hasArc, coversInc
end

type TileRef = {
	whiteRing: Frame,
	grad: UIGradient,
}

-- Fabrique une tuile V3 bleu ciel (ou jaune + contour blanc si sélectionnée)
local function createV3GridTile(
	parent: Instance,
	name: string,
	layoutOrder: number,
	isSelected: boolean,
	zIndex: number,
	onClick: () -> ()
): (Frame, TextButton, TileRef)
	local root = Instance.new("Frame")
	root.Name = name
	root.LayoutOrder = layoutOrder
	root.BackgroundTransparency = 1
	root.ZIndex = zIndex
	root.Parent = parent

	local whiteRing = Instance.new("Frame")
	whiteRing.Name = "SelectedWhiteRing"
	whiteRing.AnchorPoint = Vector2.new(0.5, 0.5)
	whiteRing.Position = UDim2.fromScale(0.5, 0.5)
	whiteRing.Size = UDim2.new(1, 6, 1, 6)
	whiteRing.BackgroundTransparency = 1
	whiteRing.Visible = isSelected
	whiteRing.ZIndex = zIndex
	whiteRing.Parent = root
	UIThemeV3.addCorner(whiteRing, 13)
	UIThemeV3.addBorderStroke(whiteRing, C.WHITE, 2.8, 0)

	local shadow = Instance.new("Frame")
	shadow.Name = "TileShadow"
	shadow.Size = UDim2.new(1, 0, 1, -2)
	shadow.Position = UDim2.new(0, 0, 0, 3)
	shadow.BackgroundColor3 = C.INK
	shadow.BorderSizePixel = 0
	shadow.ZIndex = zIndex
	shadow.Parent = root
	UIThemeV3.addCorner(shadow, 10)

	local btn = Instance.new("TextButton")
	btn.Name = "Face"
	btn.Size = UDim2.new(1, 0, 1, -2)
	btn.BackgroundColor3 = C.WHITE
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Active = true
	btn.ZIndex = zIndex + 1
	btn.Parent = root
	UIThemeV3.addCorner(btn, 10)
	UIThemeV3.addBorderStroke(btn, C.INK, 2.2, 0)

	local grad = UIThemeV3.addGradient(
		btn,
		if isSelected then C.TILE_SEL_TOP else C.TILE_TOP,
		if isSelected then C.TILE_SEL_BOT else C.TILE_BOT,
		90
	)
	UIThemeV3.addTopShine(btn, 10, zIndex + 2)

	btn.Activated:Connect(onClick)

	return root, btn, {
		whiteRing = whiteRing,
		grad = grad,
	}
end

local function setTileSelected(ref: TileRef?, isSelected: boolean)
	if not ref then
		return
	end
	ref.whiteRing.Visible = isSelected
	if isSelected then
		ref.grad.Color = ColorSequence.new(C.TILE_SEL_TOP, C.TILE_SEL_BOT)
	else
		ref.grad.Color = ColorSequence.new(C.TILE_TOP, C.TILE_BOT)
	end
end

----------------------------------------------------------------------
-- Initialisation & Construction de la coquille V3
----------------------------------------------------------------------

function InventoryDexUI.new(screenGui: ScreenGui, callbacks: InventoryDexCallbacks)
	local self = setmetatable({}, InventoryDexUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any

	self.activeTab = "inventory" -- "inventory" | "codex" | "neighbors"
	self.codexSubTab = "species" -- "species" | "recipes"
	self.sortMode = "income"
	self.filterMutation = "ALL"

	self.selectedCreatureId = nil :: string?
	self.targetSlotIndex = nil :: number?
	self.slotPickerOpen = false
	self.lastInventorySignature = ""
	self.lastSelectedCreatureDetailSig = ""

	self.selectedSpeciesId = GameConfig.SPECIES_ORDER[1]
	self.seenSpeciesClient = {} :: { [string]: boolean }
	self.newSpeciesSet = {} :: { [string]: boolean }
	self.pinnedRecipeId = nil :: string?
	self.lastCodexGridSig = ""
	self.lastCodexDetailSig = ""
	self.lastRecipesSig = ""

	self.inspectedNeighborData = nil :: any
	self.focusedNeighborCreatureId = nil :: string?
	self.lastAdmireAt = 0
	self.lastPreviewedConductorId = nil :: string?
	self.lastNeighborsSig = ""

	self.invTileRefs = {} :: { [string]: TileRef }
	self.codexTileRefs = {} :: { [string]: TileRef }
	self.neighborTileRefs = {} :: { [string]: TileRef }

	self:_buildShell()
	return self
end

function InventoryDexUI:_buildShell()
	-- Voile translucide plein écran #0A294A bloquant les clics 3D
	local overlay = UIThemeV3.createShadeBackdrop(self.gui, "InventoryDexOverlay", 30, nil)
	self.overlay = overlay

	-- Grand titre blanc détouré en haut
	local titleLbl, titleShadow = UIThemeV3.createOutlinedTitle(
		overlay,
		"Sac",
		27,
		UDim2.new(0.5, 0, 0, 30),
		36,
		"DexModalTitle"
	)
	self.titleLbl = titleLbl
	self.titleShadow = titleShadow

	-- Croix corail × en haut à droite
	self.closeBtn = UIThemeV3.createCloseButton(overlay, function()
		self:close()
	end, 42)

	-- Petite bascule discrète en haut (Sac / Carnet / Recettes / Voisins)
	local switcher = Instance.new("Frame")
	switcher.Name = "DexNavSwitcher"
	UIThemeV3.layoutHeader(switcher, titleLbl, titleShadow, 272)
	switcher.BackgroundTransparency = 1
	switcher.ZIndex = 42
	switcher.Parent = overlay

	local swL = Instance.new("UIListLayout")
	swL.FillDirection = Enum.FillDirection.Horizontal
	swL.SortOrder = Enum.SortOrder.LayoutOrder
	swL.VerticalAlignment = Enum.VerticalAlignment.Center
	swL.Padding = UDim.new(0, 8)
	swL.Parent = switcher

	local navDefs = {
		{ key = "inventory", label = "Sac", width = 48, order = 1 },
		{ key = "codex", label = "Carnet", width = 64, order = 2 },
		{ key = "recipes", label = "Recettes", width = 72, order = 3 },
		{ key = "neighbors", label = "Voisins", width = 64, order = 4 },
	}
	self.navBtns = {} :: { [string]: UIThemeV3.V3ButtonHandle }
	for _, nd in ipairs(navDefs) do
		local handle = UIThemeV3.createButton(switcher, {
			name = "Nav_" .. nd.key,
			text = nd.label,
			style = "notice",
			size = UDim2.fromOffset(nd.width, 43),
			layoutOrder = nd.order,
			textSize = 11,
			cornerRadius = 8,
			zIndex = 43,
			useDisplayFont = false,
			onActivated = function()
				self.slotPickerOpen = false
				if nd.key == "inventory" then
					self.activeTab = "inventory"
				elseif nd.key == "codex" then
					self.activeTab = "codex"
					self.codexSubTab = "species"
					self:_setConductorPreview(nil)
				elseif nd.key == "recipes" then
					self.activeTab = "codex"
					self.codexSubTab = "recipes"
					self:_setConductorPreview(nil)
				else
					self.activeTab = "neighbors"
					self:_setConductorPreview(nil)
				end
				self:_switchTabView(false)
			end,
		})
		self.navBtns[nd.key] = handle
	end

	-- Scène centrale 2 zones (identique Planche.png cadres 6 & 7)
	local stage = Instance.new("Frame")
	stage.Name = "DexContentStage"
	stage.AnchorPoint = Vector2.new(0.5, 0)
	stage.Position = UDim2.new(0.5, 0, 0, 56)
	stage.Size = UDim2.new(0.95, 0, 1, -64)
	stage.BackgroundTransparency = 1
	stage.ZIndex = 32
	stage.Parent = overlay

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(880, 520)
	sc.Parent = stage

	self.stage = stage

	self:_buildInventoryPage()
	self:_buildCodexPage()
	self:_buildNeighborsPage()
end

----------------------------------------------------------------------
-- PAGE 1 : SAC (Planche.png cadre 6 — Grille 4 col. + Fiche ivoire)
----------------------------------------------------------------------

function InventoryDexUI:_buildInventoryPage()
	local page = Instance.new("Frame")
	page.Name = "PageInventory"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.ZIndex = 32
	page.Parent = self.stage

	-- Zone gauche (~62 %)
	local leftZone = Instance.new("Frame")
	leftZone.Name = "InventoryLeftZone"
	leftZone.Size = UDim2.new(0.62, -6, 1, 0)
	leftZone.BackgroundTransparency = 1
	leftZone.ZIndex = 33
	leftZone.Parent = page

	-- Fine barre supérieure (Tri / Filtre / Capacité terrain)
	local toolbar = Instance.new("Frame")
	toolbar.Name = "InventoryToolbar"
	toolbar.Size = UDim2.new(1, 0, 0, 32)
	toolbar.BackgroundTransparency = 1
	toolbar.ZIndex = 34
	toolbar.Parent = leftZone

	local tbL = Instance.new("UIListLayout")
	tbL.FillDirection = Enum.FillDirection.Horizontal
	tbL.SortOrder = Enum.SortOrder.LayoutOrder
	tbL.VerticalAlignment = Enum.VerticalAlignment.Center
	tbL.Padding = UDim.new(0, 6)
	tbL.Parent = toolbar

	self.invSortBtn = UIThemeV3.createButton(toolbar, {
		name = "SortBtn",
		text = "Tri · Revenu",
		style = "ivory",
		size = UDim2.fromOffset(102, 30),
		layoutOrder = 1,
		textSize = 12,
		cornerRadius = 9,
		zIndex = 35,
		useDisplayFont = false,
		onActivated = function()
			self.sortMode = cycleNext(SORT_CYCLE, self.sortMode)
			self.lastInventorySignature = ""
			self:_updateInventoryPage(true)
		end,
	})

	self.invFilterBtn = UIThemeV3.createButton(toolbar, {
		name = "FilterBtn",
		text = "Filtre · Tous",
		style = "ivory",
		size = UDim2.fromOffset(108, 30),
		layoutOrder = 2,
		textSize = 12,
		cornerRadius = 9,
		zIndex = 35,
		useDisplayFont = false,
		onActivated = function()
			self.filterMutation = cycleNext(FILTER_CYCLE, self.filterMutation)
			self.lastInventorySignature = ""
			self:_updateInventoryPage(true)
		end,
	})

	local countPill, countLbl = UIThemeV3.createPillTag(toolbar, {
		name = "SlotStats",
		text = "Terrain 0/4",
		style = "notice",
		position = UDim2.fromScale(0, 0),
		anchorPoint = Vector2.new(0, 0),
		textSize = 12,
		zIndex = 35,
		minWidth = 86,
	})
	countPill.LayoutOrder = 3
	countPill.Size = UDim2.fromOffset(86, 28)
	self.invCountLbl = countLbl

	-- Bandeau contextuel Socle #X ciblé (uniquement si un socle du terrain a été touché)
	local targetBar = Instance.new("Frame")
	targetBar.Name = "TargetSlotBar"
	targetBar.Position = UDim2.new(0, 0, 0, 36)
	targetBar.Size = UDim2.new(1, 0, 0, 30)
	targetBar.BackgroundColor3 = C.TILE_SEL_TOP
	targetBar.BorderSizePixel = 0
	targetBar.Visible = false
	targetBar.ZIndex = 34
	targetBar.Parent = leftZone
	UIThemeV3.addCorner(targetBar, 9)
	UIThemeV3.addBorderStroke(targetBar, C.INK, 2, 0)

	local targetLbl = Instance.new("TextLabel")
	targetLbl.Name = "TargetSlotText"
	targetLbl.Position = UDim2.new(0, 10, 0, 0)
	targetLbl.Size = UDim2.new(1, -82, 1, 0)
	targetLbl.BackgroundTransparency = 1
	targetLbl.Font = F.UI
	targetLbl.Text = "Socle #1 ciblé"
	targetLbl.TextColor3 = C.INK
	targetLbl.TextSize = 12
	targetLbl.TextXAlignment = Enum.TextXAlignment.Left
	targetLbl.ZIndex = 35
	targetLbl.Parent = targetBar

	UIThemeV3.createButton(targetBar, {
		name = "CancelTargetBtn",
		text = "Annuler",
		style = "ivory",
		size = UDim2.fromOffset(70, 24),
		position = UDim2.new(1, -4, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		textSize = 11,
		cornerRadius = 7,
		zIndex = 35,
		useDisplayFont = false,
		onActivated = function()
			self.targetSlotIndex = nil
			self:_updateInventoryPage(true)
		end,
	})

	-- Grille scrollable 4 colonnes sur 667×375
	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "CreatureGridScroll"
	gridScroll.Position = UDim2.new(0, 0, 0, 38)
	gridScroll.Size = UDim2.new(1, 0, 1, -38)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.ScrollBarThickness = 4
	gridScroll.ScrollBarImageColor3 = C.IVORY
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.ZIndex = 33
	gridScroll.Parent = leftZone

	local gPad = Instance.new("UIPadding")
	gPad.PaddingLeft = UDim.new(0, 5)
	gPad.PaddingRight = UDim.new(0, 8)
	gPad.PaddingTop = UDim.new(0, 5)
	gPad.PaddingBottom = UDim.new(0, 10)
	gPad.Parent = gridScroll

	local gLayout = Instance.new("UIGridLayout")
	gLayout.CellSize = UDim2.new(0.25, -6, 0.30, 0)
	gLayout.CellPadding = UDim2.new(0, 6, 0, 7)
	gLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gLayout.Parent = gridScroll

	-- Fiche active à droite (~35 %, boîte ivoire #FDF9E8 contour #19344A)
	local detailBox = UIThemeV3.createCardBox(page, {
		name = "InventoryDetailCard",
		size = UDim2.new(0.36, 0, 1, 0),
		position = UDim2.new(1, 0, 0, 0),
		anchorPoint = Vector2.new(1, 0),
		cornerRadius = 16,
		zIndex = 34,
		bgColor = C.IVORY_BOX,
	})

	local detailScroll = Instance.new("ScrollingFrame")
	detailScroll.Name = "CreatureDetailScroll"
	detailScroll.Size = UDim2.fromScale(1, 1)
	detailScroll.BackgroundTransparency = 1
	detailScroll.BorderSizePixel = 0
	detailScroll.ScrollBarThickness = 4
	detailScroll.ScrollBarImageColor3 = C.INK
	detailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	detailScroll.ZIndex = 35
	detailScroll.Parent = detailBox

	local dPad = Instance.new("UIPadding")
	dPad.PaddingLeft = UDim.new(0, 10)
	dPad.PaddingRight = UDim.new(0, 10)
	dPad.PaddingTop = UDim.new(0, 8)
	dPad.PaddingBottom = UDim.new(0, 12)
	dPad.Parent = detailScroll

	local dL = Instance.new("UIListLayout")
	dL.FillDirection = Enum.FillDirection.Vertical
	dL.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dL.SortOrder = Enum.SortOrder.LayoutOrder
	dL.Padding = UDim.new(0, 6)
	dL.Parent = detailScroll

	local empty = UIThemeV3.createCardBox(page, {
		name = "EmptyInventory",
		size = UDim2.fromOffset(270, 190),
		position = UDim2.fromScale(0.5, 0.5),
		zIndex = 34,
	})
	local bag = UIThemeV3.createPictogram(empty, "bag", 70, 35)
	bag.AnchorPoint = Vector2.new(0.5, 0.5)
	bag.Position = UDim2.fromScale(0.5, 0.29)
	local message = Instance.new("TextLabel")
	message.BackgroundTransparency = 1
	message.Size = UDim2.new(1, 0, 0, 28)
	message.Position = UDim2.fromOffset(0, 92)
	message.TextColor3 = C.INK
	message.Font = F.DISPLAY
	message.TextSize = 20
	message.ZIndex = 35
	message.Parent = empty
	self.emptyMessage = message
	self.emptyAction = UIThemeV3.createButton(empty, {
		name = "EmptyAction",
		style = "cta",
		text = "",
		textSize = 16,
		size = UDim2.fromOffset(196, 42),
		position = UDim2.fromScale(0.5, 0.80),
		anchorPoint = Vector2.new(0.5, 0.5),
		zIndex = 36,
		onActivated = function()
			if self.filterMutation == "ALL" then
				self:close()
			else
				self.filterMutation = "ALL"
				self:_updateInventoryPage(true)
			end
		end,
	})
	self.emptyInventory = empty
	self.inventoryLeft = leftZone
	self.inventoryDetail = detailBox
	self.invPage = page
	self.invTargetBar = targetBar
	self.invTargetLbl = targetLbl
	self.invGridScroll = gridScroll
	self.invDetailScroll = detailScroll
end

----------------------------------------------------------------------
-- PAGE 2 : CARNET & RECETTES (Planche.png cadre 7)
----------------------------------------------------------------------

function InventoryDexUI:_buildCodexPage()
	local page = Instance.new("Frame")
	page.Name = "PageCodex"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.ZIndex = 32
	page.Parent = self.stage

	-- Vue Espèces : exactement la même géométrie 2 zones que le Sac (grille 4×3 + fiche ivoire)
	local speciesView = Instance.new("Frame")
	speciesView.Name = "SpeciesView"
	speciesView.Size = UDim2.fromScale(1, 1)
	speciesView.BackgroundTransparency = 1
	speciesView.ZIndex = 32
	speciesView.Parent = page

	local spGridScroll = Instance.new("ScrollingFrame")
	spGridScroll.Name = "SpeciesGridScroll"
	spGridScroll.Size = UDim2.new(0.62, -6, 1, 0)
	spGridScroll.BackgroundTransparency = 1
	spGridScroll.BorderSizePixel = 0
	spGridScroll.ScrollBarThickness = 4
	spGridScroll.ScrollBarImageColor3 = C.IVORY
	spGridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	spGridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	spGridScroll.ZIndex = 33
	spGridScroll.Parent = speciesView

	local spPad = Instance.new("UIPadding")
	spPad.PaddingLeft = UDim.new(0, 5)
	spPad.PaddingRight = UDim.new(0, 8)
	spPad.PaddingTop = UDim.new(0, 5)
	spPad.PaddingBottom = UDim.new(0, 8)
	spPad.Parent = spGridScroll

	local spGridL = Instance.new("UIGridLayout")
	spGridL.CellSize = UDim2.new(0.25, -6, 0.32, -5)
	spGridL.CellPadding = UDim2.new(0, 6, 0, 7)
	spGridL.SortOrder = Enum.SortOrder.LayoutOrder
	spGridL.Parent = spGridScroll

	local spDetailBox = UIThemeV3.createCardBox(speciesView, {
		name = "SpeciesDetailCard",
		size = UDim2.new(0.36, 0, 1, 0),
		position = UDim2.new(1, 0, 0, 0),
		anchorPoint = Vector2.new(1, 0),
		cornerRadius = 16,
		zIndex = 34,
		bgColor = C.IVORY_BOX,
	})

	local spDetailScroll = Instance.new("ScrollingFrame")
	spDetailScroll.Name = "SpeciesDetailScroll"
	spDetailScroll.Size = UDim2.fromScale(1, 1)
	spDetailScroll.BackgroundTransparency = 1
	spDetailScroll.BorderSizePixel = 0
	spDetailScroll.ScrollBarThickness = 4
	spDetailScroll.ScrollBarImageColor3 = C.INK
	spDetailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	spDetailScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	spDetailScroll.ZIndex = 35
	spDetailScroll.Parent = spDetailBox

	local sdPad = Instance.new("UIPadding")
	sdPad.PaddingLeft = UDim.new(0, 10)
	sdPad.PaddingRight = UDim.new(0, 10)
	sdPad.PaddingTop = UDim.new(0, 8)
	sdPad.PaddingBottom = UDim.new(0, 12)
	sdPad.Parent = spDetailScroll

	local sdL = Instance.new("UIListLayout")
	sdL.FillDirection = Enum.FillDirection.Vertical
	sdL.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sdL.SortOrder = Enum.SortOrder.LayoutOrder
	sdL.Padding = UDim.new(0, 6)
	sdL.Parent = spDetailScroll

	-- Sous-vue Recettes (6 cartes V3)
	local recipesScroll = Instance.new("ScrollingFrame")
	recipesScroll.Name = "RecipesScroll"
	recipesScroll.AnchorPoint = Vector2.new(0.5, 0)
	recipesScroll.Position = UDim2.fromScale(0.5, 0)
	recipesScroll.Size = UDim2.new(0.96, 0, 1, 0)
	recipesScroll.BackgroundTransparency = 1
	recipesScroll.BorderSizePixel = 0
	recipesScroll.ScrollBarThickness = 5
	recipesScroll.ScrollBarImageColor3 = C.IVORY
	recipesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	recipesScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	recipesScroll.Visible = false
	recipesScroll.ZIndex = 33
	recipesScroll.Parent = page

	local rPad = Instance.new("UIPadding")
	rPad.PaddingLeft = UDim.new(0, 4)
	rPad.PaddingRight = UDim.new(0, 10)
	rPad.PaddingTop = UDim.new(0, 4)
	rPad.PaddingBottom = UDim.new(0, 14)
	rPad.Parent = recipesScroll

	local rL = Instance.new("UIListLayout")
	rL.FillDirection = Enum.FillDirection.Vertical
	rL.SortOrder = Enum.SortOrder.LayoutOrder
	rL.Padding = UDim.new(0, 9)
	rL.Parent = recipesScroll

	self.codexPage = page
	self.codexSpeciesView = speciesView
	self.codexSpGridScroll = spGridScroll
	self.codexSpDetailScroll = spDetailScroll
	self.codexRecipesScroll = recipesScroll
end

----------------------------------------------------------------------
-- PAGE 3 : VOISINS & INSPECTION LECTURE SEULE (même géométrie 2 zones)
----------------------------------------------------------------------

function InventoryDexUI:_buildNeighborsPage()
	local page = Instance.new("Frame")
	page.Name = "PageNeighbors"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.ZIndex = 32
	page.Parent = self.stage

	-- Zone gauche (liste des voisins ou grille de créatures du voisin inspecté)
	local leftScroll = Instance.new("ScrollingFrame")
	leftScroll.Name = "NeighborsLeftScroll"
	leftScroll.Size = UDim2.new(0.62, -6, 1, 0)
	leftScroll.BackgroundTransparency = 1
	leftScroll.BorderSizePixel = 0
	leftScroll.ScrollBarThickness = 4
	leftScroll.ScrollBarImageColor3 = C.IVORY
	leftScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	leftScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	leftScroll.ZIndex = 33
	leftScroll.Parent = page

	local lp = Instance.new("UIPadding")
	lp.PaddingLeft = UDim.new(0, 4)
	lp.PaddingRight = UDim.new(0, 8)
	lp.PaddingTop = UDim.new(0, 4)
	lp.PaddingBottom = UDim.new(0, 12)
	lp.Parent = leftScroll

	local lL = Instance.new("UIListLayout")
	lL.FillDirection = Enum.FillDirection.Vertical
	lL.SortOrder = Enum.SortOrder.LayoutOrder
	lL.Padding = UDim.new(0, 8)
	lL.Parent = leftScroll

	-- Fiche droite en lecture seule (boîte ivoire #FDF9E8)
	local rightBox = UIThemeV3.createCardBox(page, {
		name = "NeighborDetailCard",
		size = UDim2.new(0.36, 0, 1, 0),
		position = UDim2.new(1, 0, 0, 0),
		anchorPoint = Vector2.new(1, 0),
		cornerRadius = 16,
		zIndex = 34,
		bgColor = C.IVORY_BOX,
	})

	local rightScroll = Instance.new("ScrollingFrame")
	rightScroll.Name = "NeighborDetailScroll"
	rightScroll.Size = UDim2.fromScale(1, 1)
	rightScroll.BackgroundTransparency = 1
	rightScroll.BorderSizePixel = 0
	rightScroll.ScrollBarThickness = 4
	rightScroll.ScrollBarImageColor3 = C.INK
	rightScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rightScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	rightScroll.ZIndex = 35
	rightScroll.Parent = rightBox

	local rp = Instance.new("UIPadding")
	rp.PaddingLeft = UDim.new(0, 10)
	rp.PaddingRight = UDim.new(0, 10)
	rp.PaddingTop = UDim.new(0, 8)
	rp.PaddingBottom = UDim.new(0, 12)
	rp.Parent = rightScroll

	local rL = Instance.new("UIListLayout")
	rL.FillDirection = Enum.FillDirection.Vertical
	rL.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rL.SortOrder = Enum.SortOrder.LayoutOrder
	rL.Padding = UDim.new(0, 6)
	rL.Parent = rightScroll

	-- État vide solitaire centré
	local emptyCard = UIThemeV3.createCardBox(page, {
		name = "SoloServerEmptyCard",
		size = UDim2.fromOffset(380, 118),
		position = UDim2.fromScale(0.5, 0.44),
		anchorPoint = Vector2.new(0.5, 0.5),
		cornerRadius = 16,
		zIndex = 34,
		bgColor = C.IVORY_BOX,
	})
	emptyCard.Visible = false

	local emptyLbl = Instance.new("TextLabel")
	local house = UIThemeV3.createPictogram(emptyCard, "home", 52, 35)
	house.AnchorPoint = Vector2.new(0.5, 0.5)
	house.Position = UDim2.fromScale(0.5, 0.35)
	emptyLbl.Size = UDim2.new(1, -28, 0, 32)
	emptyLbl.Position = UDim2.new(0, 14, 1, -45)
	emptyLbl.BackgroundTransparency = 1
	emptyLbl.Font = F.DISPLAY
	emptyLbl.Text = "Pas encore de voisins"
	emptyLbl.TextColor3 = C.INK
	emptyLbl.TextSize = 20
	emptyLbl.TextWrapped = true
	emptyLbl.ZIndex = 35
	emptyLbl.Parent = emptyCard

	self.neighborsPage = page
	self.neighborsLeftScroll = leftScroll
	self.neighborsRightBox = rightBox
	self.neighborsRightScroll = rightScroll
	self.neighborsEmptyCard = emptyCard
end

----------------------------------------------------------------------
-- API PUBLIQUE & CYCLE DE VIE (libération propre des ViewportFrames)
----------------------------------------------------------------------

function InventoryDexUI:_setConductorPreview(creatureId: string?)
	if self.lastPreviewedConductorId == creatureId then
		return
	end
	self.lastPreviewedConductorId = creatureId
	if self.callbacks.onSelectConductorPreview then
		self.callbacks.onSelectConductorPreview(creatureId)
	end
end

function InventoryDexUI:_releaseAllDynamicViewports()
	clearChildren(self.invGridScroll)
	clearChildren(self.invDetailScroll)
	clearChildren(self.codexSpGridScroll)
	clearChildren(self.codexSpDetailScroll)
	clearChildren(self.codexRecipesScroll)
	clearChildren(self.neighborsLeftScroll)
	clearChildren(self.neighborsRightScroll)
	self.invTileRefs = {}
	self.codexTileRefs = {}
	self.neighborTileRefs = {}
	self.lastInventorySignature = ""
	self.lastSelectedCreatureDetailSig = ""
	self.lastCodexGridSig = ""
	self.lastCodexDetailSig = ""
	self.lastRecipesSig = ""
	self.lastNeighborsSig = ""
end

function InventoryDexUI:_trackDiscoveredSpecies(state: any)
	local disc = state and state.profile and state.profile.codex and state.profile.codex.discoveredSpecies
	if type(disc) ~= "table" then
		return
	end
	local firstPass = next(self.seenSpeciesClient) == nil
	for spId in pairs(disc) do
		if not self.seenSpeciesClient[spId] then
			self.seenSpeciesClient[spId] = true
			if not firstPass then
				self.newSpeciesSet[spId] = true
			end
		end
	end
	if type(state.newSpeciesIds) == "table" then
		for spId, flag in pairs(state.newSpeciesIds) do
			if flag == true then
				self.newSpeciesSet[spId] = true
			end
		end
	end
end

function InventoryDexUI:isOpen(): boolean
	return self.overlay.Visible
end

function InventoryDexUI:open(state: { [string]: any }, tabName: string?, context: { [string]: any }?)
	local wasOpen = self.overlay.Visible
	self.state = state
	self:_trackDiscoveredSpecies(state)

	if tabName == "inventory" or tabName == "codex" or tabName == "neighbors" then
		self.activeTab = tabName
	elseif tabName == "recipes" then
		self.activeTab = "codex"
		self.codexSubTab = "recipes"
	end

	if type(context) == "table" then
		if context.targetSlotIndex ~= nil then
			self.targetSlotIndex = tonumber(context.targetSlotIndex)
		else
			self.targetSlotIndex = nil
		end
		if type(context.focusCreatureId) == "string" then
			self.selectedCreatureId = context.focusCreatureId
		end
		if type(context.focusSpeciesId) == "string" and GameConfig.SPECIES[context.focusSpeciesId] then
			self.selectedSpeciesId = context.focusSpeciesId
		end
		if context.codexSubTab == "species" or context.codexSubTab == "recipes" then
			self.codexSubTab = context.codexSubTab
		end
	else
		self.targetSlotIndex = nil
	end

	self.slotPickerOpen = false
	self.overlay.Visible = true
	if not wasOpen and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(true)
	end
	self:_switchTabView(true)
end

function InventoryDexUI:openNeighborInspection(state: { [string]: any }, targetUserId: number, focusCreatureId: string?)
	local wasOpen = self.overlay.Visible
	self.state = state
	self.activeTab = "neighbors"
	self.focusedNeighborCreatureId = focusCreatureId
	self.targetSlotIndex = nil
	self.overlay.Visible = true
	if not wasOpen and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(true)
	end
	self:_loadNeighborInspection(targetUserId)
end

function InventoryDexUI:close()
	if not self.overlay.Visible then
		return
	end
	self.overlay.Visible = false
	self.slotPickerOpen = false
	self.targetSlotIndex = nil
	self:_setConductorPreview(nil)
	self:_releaseAllDynamicViewports()
	if self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(false)
	end
	self.callbacks.onClosed()
end

function InventoryDexUI:updateState(state: { [string]: any })
	self.state = state
	self:_trackDiscoveredSpecies(state)
	if not self.overlay.Visible then
		return
	end
	if self.activeTab == "inventory" then
		self:_updateInventoryPage(false)
	elseif self.activeTab == "codex" then
		self:_renderCodexPage(false)
	else
		self:_renderNeighborsPage(false)
	end
end

function InventoryDexUI:_loadNeighborInspection(targetUserId: number)
	self.inspectedNeighborData = { loading = true, userId = targetUserId }
	self.lastNeighborsSig = ""
	self:_switchTabView(true)
	task.spawn(function()
		local resp = self.callbacks.onInspectNeighbor(targetUserId)
		if resp and resp.ok and resp.data then
			self.inspectedNeighborData = resp.data
		else
			self.inspectedNeighborData = { errorMsg = "Impossible d'inspecter ce terrain pour le moment." }
		end
		if self.overlay.Visible and self.activeTab == "neighbors" then
			self.lastNeighborsSig = ""
			self:_renderNeighborsPage(true)
		end
	end)
end

function InventoryDexUI:_updateHeaderNavAndTitle()
	local activeNavKey = if self.activeTab == "codex"
		then (if self.codexSubTab == "recipes" then "recipes" else "codex")
		else self.activeTab

	for key, handle in pairs(self.navBtns) do
		handle.setStyle(if key == activeNavKey then "gold" else "notice")
	end

	local profile = self.state and self.state.profile
	local codex = (profile and profile.codex) or {}
	local spCount = 0
	for _ in pairs(codex.discoveredSpecies or {}) do
		spCount += 1
	end
	local recCount = 0
	for _ in pairs(codex.discoveredRecipes or {}) do
		recCount += 1
	end

	local title = "Sac"
	if self.activeTab == "codex" then
		if self.codexSubTab == "recipes" then
			title = string.format("Recettes · %d/%d", recCount, #GameConfig.RECIPE_ORDER)
		else
			title = string.format("Carnet · %d/%d", spCount, #GameConfig.SPECIES_ORDER)
		end
	elseif self.activeTab == "neighbors" then
		local insp = self.inspectedNeighborData
		if insp and not insp.loading and not insp.errorMsg then
			local ownerName = tostring(insp.ownerName or insp.displayName or "Voisin")
			title = "Chez " .. string.sub(ownerName, 1, 14)
		else
			title = "Voisins"
		end
	end
	UIThemeV3.setOutlinedTitleText(self.titleLbl, self.titleShadow, title)
end

function InventoryDexUI:_switchTabView(forceRebuild: boolean)
	self:_updateHeaderNavAndTitle()

	-- Libère les viewports des vues inactives pour éviter toute accumulation mémoire
	if self.activeTab ~= "inventory" and self.lastInventorySignature ~= "" then
		clearChildren(self.invGridScroll)
		clearChildren(self.invDetailScroll)
		self.invTileRefs = {}
		self.lastInventorySignature = ""
		self.lastSelectedCreatureDetailSig = ""
	end
	if self.activeTab ~= "codex" or self.codexSubTab ~= "species" then
		if self.lastCodexGridSig ~= "" then
			clearChildren(self.codexSpGridScroll)
			clearChildren(self.codexSpDetailScroll)
			self.codexTileRefs = {}
			self.lastCodexGridSig = ""
			self.lastCodexDetailSig = ""
		end
	end
	if self.activeTab ~= "codex" or self.codexSubTab ~= "recipes" then
		if self.lastRecipesSig ~= "" then
			clearChildren(self.codexRecipesScroll)
			self.lastRecipesSig = ""
		end
	end
	if self.activeTab ~= "neighbors" and self.lastNeighborsSig ~= "" then
		clearChildren(self.neighborsLeftScroll)
		clearChildren(self.neighborsRightScroll)
		self.neighborTileRefs = {}
		self.lastNeighborsSig = ""
	end

	self.invPage.Visible = (self.activeTab == "inventory")
	self.codexPage.Visible = (self.activeTab == "codex")
	self.neighborsPage.Visible = (self.activeTab == "neighbors")

	if not self.state or not self.state.profile then
		return
	end

	if self.activeTab == "inventory" then
		self:_updateInventoryPage(forceRebuild)
	elseif self.activeTab == "codex" then
		self:_renderCodexPage(forceRebuild)
	else
		self:_renderNeighborsPage(forceRebuild)
	end
end

----------------------------------------------------------------------
-- RENDU VUE 1 : SAC (GRILLE 4 COL. STABLE + FICHE IVOIRE)
----------------------------------------------------------------------

function InventoryDexUI:_buildFilteredSortedCreatures(): ({ { creature: any, income: any } }, { [number]: any }, number, number)
	local profile = self.state.profile
	local creatures = profile.creatures or {}
	local maxSlots = (profile.upgrades and profile.upgrades.plotSlots) or 4

	local slotOwnerMap: { [number]: any } = {}
	local placedCount = 0
	for _, c in ipairs(creatures) do
		if c.slotIndex ~= nil then
			slotOwnerMap[c.slotIndex] = c
			placedCount += 1
		end
	end

	for _, egg in profile.pendingEggs do
		if egg.slotIndex then
			slotOwnerMap[egg.slotIndex] = egg
			placedCount += 1
		end
	end
	local incCtx = {
		plotArcActive = self.state.myArcActive == true,
		effectiveWeather = tostring(self.state.effectiveWeather or self.state.weather or "clear"),
	}

	local filtered: { { creature: any, income: any } } = {}
	for _, c in ipairs(creatures) do
		if self.filterMutation == "ALL" or hasMutation(c.mutations, self.filterMutation) then
			table.insert(filtered, {
				creature = c,
				income = Genetics.computeCreatureIncomePerSec(c, profile, incCtx),
			})
		end
	end

	table.sort(filtered, function(a, b)
		if self.sortMode == "species" then
			local sa = GameConfig.SPECIES[a.creature.speciesId]
			local sb = GameConfig.SPECIES[b.creature.speciesId]
			local oa = if sa then sa.codexOrder else 99
			local ob = if sb then sb.codexOrder else 99
			if oa ~= ob then
				return oa < ob
			end
		elseif self.sortMode == "generation" then
			local ga = tonumber(a.creature.generation) or 1
			local gb = tonumber(b.creature.generation) or 1
			if ga ~= gb then
				return ga > gb
			end
		elseif self.sortMode == "mutations" then
			local ma = #(a.creature.mutations or {})
			local mb = #(b.creature.mutations or {})
			if ma ~= mb then
				return ma > mb
			end
		end
		local cmp = BigInt.compare(a.income, b.income)
		if cmp ~= 0 then
			return cmp > 0
		end
		return tostring(a.creature.id) < tostring(b.creature.id)
	end)

	return filtered, slotOwnerMap, placedCount, maxSlots
end

function InventoryDexUI:_computeInventorySignature(
	filtered: { { creature: any, income: any } },
	placedCount: number,
	maxSlots: number
): string
	local parts = table.create(#filtered + 2)
	parts[1] = string.format("%s|%s|%d|%d", self.filterMutation, self.sortMode, placedCount, maxSlots)
	for i, item in ipairs(filtered) do
		local c = item.creature
		local mutStr = if c.mutations then table.concat(c.mutations, ",") else ""
		parts[i + 1] = string.format(
			"%s:%s:%s:%s:%d:%s:%s",
			tostring(c.id),
			tostring(c.speciesId),
			tostring(c.slotIndex or 0),
			if c.locked then "1" else "0",
			tonumber(c.generation) or 1,
			tostring(c.size or "Normal"),
			mutStr
		)
	end
	return table.concat(parts, ";")
end

function InventoryDexUI:_updateInventoryPage(forceRebuild: boolean)
	local profile = self.state and self.state.profile
	if not profile then
		return
	end

	self:_updateHeaderNavAndTitle()

	local filtered, slotOwnerMap, placedCount, maxSlots = self:_buildFilteredSortedCreatures()

	local noResults = #filtered == 0
	self.emptyInventory.Visible = noResults
	self.inventoryLeft.Visible = not noResults
	self.inventoryDetail.Visible = not noResults
	if noResults then
		local all = self.filterMutation == "ALL"
		self.emptyMessage.Text = if all then "Ton sac est vide" else "Aucun résultat"
		self.emptyAction.setText(if all then "Retour au terrain" else "Tout afficher")
	end
	self.invSortBtn.setText("Tri · " .. (SORT_SHORT_LABELS[self.sortMode] or "Revenu"))
	self.invFilterBtn.setText(getFilterShortLabel(self.filterMutation))
	self.invFilterBtn.setStyle(if self.filterMutation ~= "ALL" then "blue" else "ivory")
	self.invCountLbl.Text = string.format("Terrain %d/%d", placedCount, maxSlots)

	if self.targetSlotIndex ~= nil then
		self.invTargetBar.Visible = true
		self.invTargetLbl.Text = string.format("Socle #%d ciblé", self.targetSlotIndex)
		self.invGridScroll.Position = UDim2.new(0, 0, 0, 72)
		self.invGridScroll.Size = UDim2.new(1, 0, 1, -72)
	else
		self.invTargetBar.Visible = false
		self.invGridScroll.Position = UDim2.new(0, 0, 0, 38)
		self.invGridScroll.Size = UDim2.new(1, 0, 1, -38)
	end

	-- Préserver selectedCreatureId par ID individuel
	local selectedItem: { creature: any, income: any }? = nil
	if self.selectedCreatureId ~= nil then
		for _, item in ipairs(filtered) do
			if item.creature.id == self.selectedCreatureId then
				selectedItem = item
				break
			end
		end
	end
	if not selectedItem and #filtered > 0 then
		selectedItem = filtered[1]
		self.selectedCreatureId = selectedItem.creature.id
	elseif #filtered == 0 then
		self.selectedCreatureId = nil
	end

	if selectedItem then
		local sp = GameConfig.SPECIES[selectedItem.creature.speciesId]
		if sp and sp.isConductive == true then
			self:_setConductorPreview(selectedItem.creature.id)
		else
			self:_setConductorPreview(nil)
		end
	else
		self:_setConductorPreview(nil)
	end

	-- Ne reconstruire la grille que si la signature change (préserve CanvasPosition & Viewports)
	local sig = self:_computeInventorySignature(filtered, placedCount, maxSlots)
	if forceRebuild or sig ~= self.lastInventorySignature then
		self.lastInventorySignature = sig
		local savedGridPos = self.invGridScroll.CanvasPosition
		clearChildren(self.invGridScroll)
		self.invTileRefs = {}

		if #filtered > 0 then
			for idx, item in ipairs(filtered) do
				local c = item.creature
				local spDef = GameConfig.SPECIES[c.speciesId]
				local isSel = (c.id == self.selectedCreatureId)
				local isPlaced = c.slotIndex ~= nil
				local isLocked = c.locked == true
				local domMut = CreatureVisuals.getDominantMutation(c.mutations)

				local _, faceBtn, tileRef = createV3GridTile(
					self.invGridScroll,
					"Cell_" .. tostring(c.id),
					idx,
					isSel,
					34,
					function()
						self.selectedCreatureId = c.id
						self.slotPickerOpen = false
						self:_refreshInventorySelectionHighlight()
						self:_renderCreatureDetail(item, slotOwnerMap, maxSlots, true)
						if spDef and spDef.isConductive == true then
							self:_setConductorPreview(c.id)
						else
							self:_setConductorPreview(nil)
						end
					end
				)
				self.invTileRefs[c.id] = tileRef

				-- Portrait 3D uniforme et transparent
				createTransparentPortrait(faceBtn, {
					speciesId = c.speciesId,
					mutations = c.mutations,
					size = c.size,
					uniformGridScale = true,
					sizeUdim = UDim2.new(1, -6, 1, -20),
					position = UDim2.new(0, 3, 0, 2),
					zIndex = 36,
				})

				-- Micro-badge socle (#1)
				if isPlaced then
					local slotBadge = Instance.new("TextLabel")
					slotBadge.Name = "SlotBadge"
					slotBadge.Position = UDim2.new(0, 4, 0, 4)
					slotBadge.Size = UDim2.fromOffset(22, 16)
					slotBadge.BackgroundColor3 = C.GREEN_OK
					slotBadge.BorderSizePixel = 0
					slotBadge.Font = F.UI
					slotBadge.Text = "#" .. tostring(c.slotIndex)
					slotBadge.TextColor3 = C.WHITE
					slotBadge.TextSize = 10
					slotBadge.ZIndex = 38
					slotBadge.Parent = faceBtn
					UIThemeV3.addCorner(slotBadge, 5)
					UIThemeV3.addBorderStroke(slotBadge, C.INK, 1.4, 0)
				end

				-- Cadenas vectoriel natif si protégé (favori)
				if isLocked then
					local lockIcon = UIThemeV3.createPictogram(faceBtn, "lock", 15, 38)
					lockIcon.AnchorPoint = Vector2.new(1, 0)
					lockIcon.Position = UDim2.new(1, -4, 0, 4)
				end

				-- Pastille discrète de mutation dominante
				if domMut and MUTATION_DOT_COLORS[domMut] then
					local dot = Instance.new("Frame")
					dot.Name = "MutDot"
					dot.AnchorPoint = Vector2.new(1, 1)
					dot.Position = UDim2.new(1, -5, 1, -18)
					dot.Size = UDim2.fromOffset(10, 10)
					dot.BackgroundColor3 = MUTATION_DOT_COLORS[domMut]
					dot.BorderSizePixel = 0
					dot.ZIndex = 38
					dot.Parent = faceBtn
					UIThemeV3.addCorner(dot, 999)
					UIThemeV3.addBorderStroke(dot, C.INK, 1.4, 0)
				end

				-- Nom court en bas de tuile (ZÉRO bouton répété sur les cartes !)
				local nameLbl = Instance.new("TextLabel")
				nameLbl.Name = "ShortName"
				nameLbl.AnchorPoint = Vector2.new(0.5, 1)
				nameLbl.Position = UDim2.new(0.5, 0, 1, -3)
				nameLbl.Size = UDim2.new(1, -6, 0, 15)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = F.DISPLAY
				nameLbl.Text = if spDef then spDef.nameFr else tostring(c.speciesId)
				nameLbl.TextColor3 = C.INK
				nameLbl.TextSize = 11
				nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
				nameLbl.TextXAlignment = Enum.TextXAlignment.Center
				nameLbl.ZIndex = 38
				nameLbl.Parent = faceBtn
			end
		end

		self.invGridScroll.CanvasPosition = savedGridPos
	else
		self:_refreshInventorySelectionHighlight()
	end

	self:_renderCreatureDetail(selectedItem, slotOwnerMap, maxSlots, forceRebuild)
end

function InventoryDexUI:_refreshInventorySelectionHighlight()
	for cid, ref in pairs(self.invTileRefs) do
		setTileSelected(ref, cid == self.selectedCreatureId)
	end
end

function InventoryDexUI:_renderCreatureDetail(
	selectedItem: { creature: any, income: any }?,
	slotOwnerMap: { [number]: any },
	maxSlots: number,
	forceRebuild: boolean
)
	local profile = self.state and self.state.profile


	local detailSig = "NONE"
	if selectedItem then
		local c = selectedItem.creature
		local mutStr = if c.mutations then table.concat(c.mutations, ",") else ""
		local occParts = {}
		for s = 1, maxSlots do
			local o = slotOwnerMap[s]
			occParts[s] = if o then (tostring(o.id or o.eggInstanceId) .. ":" .. tostring(o.speciesId)) else "_"
		end
		detailSig = string.format(
			"%s|%s|%s|%d|%s|%s|%s|%s|%s|%d|%s",
			tostring(c.id)..":"..tostring(c.level)..":"..tostring(table.find(self.state.carried,c.id)),
			tostring(c.slotIndex or 0),
			if c.locked then "1" else "0",
			tonumber(c.generation) or 1,
			tostring(c.size or "Normal"),
			mutStr,
			BigInt.formatCompactFloor(selectedItem.income),
			tostring(self.targetSlotIndex or 0),
			if self.slotPickerOpen then "1" else "0",
			maxSlots,
			table.concat(occParts, ",")
		)
	end

	if not forceRebuild and detailSig == self.lastSelectedCreatureDetailSig then
		return
	end
	self.lastSelectedCreatureDetailSig = detailSig

	local savedDetailPos = if forceRebuild then Vector2.zero else self.invDetailScroll.CanvasPosition
	clearChildren(self.invDetailScroll)

	if not selectedItem then
		return
	end
	local c = selectedItem.creature
	local spDef = GameConfig.SPECIES[c.speciesId]
	local szDef = GameConfig.SIZES[c.size or "Normal"]
	local isPlaced = c.slotIndex ~= nil
	local isLocked = c.locked == true
	local isCond = spDef and spDef.isConductive == true

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Grand portrait 3D (respecte Tiny / Normal / Titanic !)
	local portraitHost = Instance.new("Frame")
	portraitHost.Name = "DetailPortrait"
	portraitHost.LayoutOrder = nextOrder()
	local height = math.clamp(self.stage.AbsoluteSize.Y - 274, 66, 196)
	portraitHost.Size = UDim2.new(1, 0, 0, height)
	portraitHost.BackgroundTransparency = 1
	portraitHost.ZIndex = 36
	portraitHost.Parent = self.invDetailScroll

	createTransparentPortrait(portraitHost, {
		speciesId = c.speciesId,
		mutations = c.mutations,
		size = c.size,
		uniformGridScale = false,
		sizeUdim = UDim2.fromScale(1, 1),
		zIndex = 36,
		spin = not self.state.profile.settings.reducedMotion,
	})

	-- Nom centré
	local nameLbl = Instance.new("TextLabel")
	nameLbl.LayoutOrder = nextOrder()
	nameLbl.Size = UDim2.new(1, 0, 0, 24)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = F.DISPLAY
	nameLbl.Text = (if spDef then spDef.nameFr else tostring(c.speciesId)) .. " · Niv. " .. (c.level or 1)
	nameLbl.TextColor3 = C.INK
	nameLbl.TextSize = 20
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.ZIndex = 36
	nameLbl.Parent = self.invDetailScroll

	-- Revenu réel + taille + gén. + emplacement
	local metaLbl = Instance.new("TextLabel")
	metaLbl.LayoutOrder = nextOrder()
	metaLbl.Size = UDim2.new(1, 0, 0, 18)
	metaLbl.BackgroundTransparency = 1
	metaLbl.Font = F.UI
	local level = c.level or 1
	local canLevel = level < GameConfig.MAX_CREATURE_LEVEL
	local rate = BigInt.formatCompactFloor(selectedItem.income) .. "/s"
	if canLevel then
		local nextCr = table.clone(c)
		nextCr.level = level + 1
		local projected = Genetics.computeCreatureIncomePerSec(nextCr, profile, {
			plotArcActive = self.state.myArcActive == true,
			effectiveWeather = self.state.effectiveWeather or "clear",
		})
		rate ..= " → " .. BigInt.formatCompactFloor(projected) .. "/s"
	end
	metaLbl.Text = rate
	metaLbl.TextColor3 = C.GREEN_OK
	metaLbl.TextScaled = true
	metaLbl.ZIndex = 36
	metaLbl.Parent = self.invDetailScroll
	metaLbl.Size = UDim2.new(1, -40, 0, 18)
	UIThemeV3.addCoin(metaLbl, 16)
	local mc = Instance.new("UITextSizeConstraint")
	mc.MinTextSize = 11
	mc.MaxTextSize = 17
	mc.Parent = metaLbl

	local cost = if canLevel then Genetics.levelCost(c) else nil
	local price = if cost then "Niv. " .. (level + 1) .. "  ·  " .. BigInt.formatCompactCeil(cost) else "Niveau max"
	local levelButton: UIThemeV3.V3ButtonHandle
	levelButton = UIThemeV3.createButton(self.invDetailScroll, {
		name = "LevelUp",
		text = price,
		style = if canLevel then "gold" else "disabled",
		size = UDim2.new(1, 0, 0, 38),
		layoutOrder = nextOrder(),
		textSize = 18,
		zIndex = 36,
		onActivated = function()
			local coins = BigInt.fromString(tostring(self.state.profile.coins))
			if cost and BigInt.lt(coins, cost) then
				local missing = BigInt.formatCompactCeil(BigInt.sub(cost, coins))
				levelButton.setText("Il manque " .. missing, true)
				levelButton.setStyle("coral")
				task.delay(1.4, function()
					if levelButton.root.Parent then
						levelButton.setStyle("gold")
						levelButton.setText(price, true)
					end
				end)
				return
			end
			self.callbacks.onLevelUp(c.id, level)
		end,
	})
	if cost then
		levelButton.setText(price, true)
	end
	if isCond then
		local condTag = Instance.new("TextLabel")
		condTag.LayoutOrder = 101
		condTag.Size = UDim2.new(1, 0, 0, 16)
		condTag.BackgroundTransparency = 1
		condTag.Font = F.UI
		condTag.Text = "⚡ Conducteur"
		condTag.TextColor3 = C.INK
		condTag.TextSize = 11
		condTag.ZIndex = 36
		condTag.Parent = self.invDetailScroll
	end

	-- Badges de toutes les mutations & taille non-normale
	if (c.mutations and #c.mutations > 0) or (c.size and c.size ~= "Normal") then
		local mutHost = Instance.new("Frame")
		mutHost.LayoutOrder = nextOrder()
		mutHost.Size = UDim2.new(1, 0, 0, 0)
		mutHost.AutomaticSize = Enum.AutomaticSize.Y
		mutHost.BackgroundTransparency = 1
		mutHost.ZIndex = 36
		mutHost.Parent = self.invDetailScroll

		local badges = PortraitReveal.createMutationBadges(mutHost, c.mutations or {}, c.size, true)
		if badges then
			badges.ZIndex = 37
			local bLayout = badges:FindFirstChildOfClass("UIListLayout")
			if bLayout then
				bLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			end
		end
	end

	-- Lignée si issu d'une fusion
	if c.parentSpecies and #c.parentSpecies == 2 then
		local pA = GameConfig.SPECIES[c.parentSpecies[1]]
		local pB = GameConfig.SPECIES[c.parentSpecies[2]]
		local linLbl = Instance.new("TextLabel")
		linLbl.LayoutOrder = 100
		linLbl.Size = UDim2.new(1, 0, 0, 16)
		linLbl.BackgroundTransparency = 1
		linLbl.Font = F.BODY
		linLbl.Text = string.format(
			"Lignée : %s × %s",
			if pA then pA.nameFr else tostring(c.parentSpecies[1]),
			if pB then pB.nameFr else tostring(c.parentSpecies[2])
		)
		linLbl.TextColor3 = C.DISABLED_INK
		linLbl.TextSize = 11
		linLbl.TextTruncate = Enum.TextTruncate.AtEnd
		linLbl.ZIndex = 36
		linLbl.Parent = self.invDetailScroll
	end

	local actions = Instance.new("Frame")
	actions.Name = "CreatureActions"
	actions.Size = UDim2.new(1, 0, 0, 42)
	actions.BackgroundTransparency = 1
	actions.LayoutOrder = nextOrder()
	actions.ZIndex = 36
	actions.Parent = self.invDetailScroll

	-- Bouton 1 : Protéger / Protégé ✓ (style "blue", mis à jour uniquement sur confirmation serveur via updateState)
	UIThemeV3.createButton(actions, {
		name = "ProtectBtn",
		text = if isLocked then "Protégé ✓" else "Protéger",
		style = "blue",
		size = UDim2.new(0.5, -3, 1, 0),
		layoutOrder = nextOrder(),
		textSize = 14,
		cornerRadius = 11,
		zIndex = 36,
		useDisplayFont = false,
		onActivated = function()
			self.callbacks.onToggleLock(c.id)
		end,
	})

	-- Transport vers le laboratoire
	UIThemeV3.createButton(actions, {
		name = "SendToLabBtn",
		text = if table.find(self.state.carried,c.id) then "Reposer" else "Prendre",
		style = if isLocked then "disabled" else "cta",
		size = UDim2.new(0.5, -3, 1, 0),
		position = UDim2.new(0.5, 3, 0, 0),
		layoutOrder = nextOrder(),
		textSize = 13,
		cornerRadius = 10,
		zIndex = 36,
		useDisplayFont = false,
		onActivated = function()
			if isLocked then
				self.callbacks.onToast("Retire d'abord la protection avant d'envoyer ce monstre au labo.", C.CTA_BOT)
				return
			end
			if self.callbacks.onSendToLab then
				self.callbacks.onSendToLab(c.id)
			else
				self:close()
			end
		end,
	})

	-- Bouton 2 : Placer / Socles / Remplacer / Retirer
	local freeSlot: number? = nil
	for s = 1, maxSlots do
		if not slotOwnerMap[s] then
			freeSlot = s
			break
		end
	end

	if self.targetSlotIndex ~= nil then
		local targetIdx = self.targetSlotIndex
		UIThemeV3.createButton(self.invDetailScroll, {
			name = "PlaceTargetBtn",
			text = string.format("Placer sur #%d", targetIdx),
			style = "cta",
			size = UDim2.new(1, 0, 0, 38),
			layoutOrder = nextOrder(),
			textSize = 14,
			cornerRadius = 11,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				local slotToUse = self.targetSlotIndex
				self.targetSlotIndex = nil
				if slotToUse then
					if isPlaced then
						self.callbacks.onMoveCreatureSlot(c.id, slotToUse)
					else
						self.callbacks.onPlaceCreature(c.id, slotToUse)
					end
				end
			end,
		})
	else
		local placeRow = Instance.new("Frame")
		placeRow.Name = "PlaceActions"
		placeRow.LayoutOrder = nextOrder()
		placeRow.Size = UDim2.new(1, 0, 0, 38)
		placeRow.BackgroundTransparency = 1
		placeRow.ZIndex = 36
		placeRow.Parent = self.invDetailScroll

		local prL = Instance.new("UIListLayout")
		prL.FillDirection = Enum.FillDirection.Horizontal
		prL.SortOrder = Enum.SortOrder.LayoutOrder
		prL.Padding = UDim.new(0, 6)
		prL.Parent = placeRow

		if not isPlaced then
			-- Si terrain plein : ouvre le sélecteur de socles pour remplacer un occupant explicitement !
			UIThemeV3.createButton(placeRow, {
				name = "PlacePrimaryBtn",
				text = if freeSlot then "Placer" else "Remplacer…",
				style = "cta",
				size = UDim2.new(0.56, -3, 1, 0),
				layoutOrder = 1,
				textSize = 13,
				cornerRadius = 10,
				zIndex = 36,
				useDisplayFont = false,
				onActivated = function()
					if freeSlot then
						self.callbacks.onPlaceCreature(c.id, freeSlot)
					else
						self.slotPickerOpen = not self.slotPickerOpen
						if self.slotPickerOpen and isCond then
							self:_setConductorPreview(c.id)
						end
						self:_renderCreatureDetail(selectedItem, slotOwnerMap, maxSlots, true)
					end
				end,
			})

			UIThemeV3.createButton(placeRow, {
				name = "SlotPickerToggleBtn",
				text = if self.slotPickerOpen then "Fermer" else "Socles",
				style = "ivory",
				size = UDim2.new(0.44, -3, 1, 0),
				layoutOrder = 2,
				textSize = 13,
				cornerRadius = 10,
				zIndex = 36,
				useDisplayFont = false,
				onActivated = function()
					self.slotPickerOpen = not self.slotPickerOpen
					if self.slotPickerOpen and isCond then
						self:_setConductorPreview(c.id)
					end
					self:_renderCreatureDetail(selectedItem, slotOwnerMap, maxSlots, true)
				end,
			})
		else
			UIThemeV3.createButton(placeRow, {
				name = "SlotPickerToggleBtn",
				text = if self.slotPickerOpen then "Fermer" else "Socles",
				style = "ivory",
				size = UDim2.new(0.54, -3, 1, 0),
				layoutOrder = 1,
				textSize = 13,
				cornerRadius = 10,
				zIndex = 36,
				useDisplayFont = false,
				onActivated = function()
					self.slotPickerOpen = not self.slotPickerOpen
					if self.slotPickerOpen and isCond then
						self:_setConductorPreview(c.id)
					end
					self:_renderCreatureDetail(selectedItem, slotOwnerMap, maxSlots, true)
				end,
			})

			UIThemeV3.createButton(placeRow, {
				name = "RemoveSlotBtn",
				text = "Retirer",
				style = "coral",
				size = UDim2.new(0.46, -3, 1, 0),
				layoutOrder = 2,
				textSize = 13,
				cornerRadius = 10,
				zIndex = 36,
				useDisplayFont = false,
				onActivated = function()
					self.slotPickerOpen = false
					self.callbacks.onPlaceCreature(c.id, nil)
				end,
			})
		end
	end

	-- Mini-sélecteur de socles #1..#maxSlots avec prévisualisation d'Arc Conducteur et remplacement clair
	if self.slotPickerOpen then
		local pickerBox = Instance.new("Frame")
		pickerBox.Name = "SlotPickerBox"
		pickerBox.LayoutOrder = nextOrder()
		pickerBox.Size = UDim2.new(1, 0, 0, 0)
		pickerBox.AutomaticSize = Enum.AutomaticSize.Y
		pickerBox.BackgroundColor3 = C.IVORY_SOFT
		pickerBox.BorderSizePixel = 0
		pickerBox.ZIndex = 36
		pickerBox.Parent = self.invDetailScroll
		UIThemeV3.addCorner(pickerBox, 10)
		UIThemeV3.addBorderStroke(pickerBox, C.INK, 1.8, 0)

		local pp = Instance.new("UIPadding")
		pp.PaddingLeft = UDim.new(0, 6)
		pp.PaddingRight = UDim.new(0, 6)
		pp.PaddingTop = UDim.new(0, 6)
		pp.PaddingBottom = UDim.new(0, 6)
		pp.Parent = pickerBox

		local pL = Instance.new("UIListLayout")
		pL.FillDirection = Enum.FillDirection.Vertical
		pL.SortOrder = Enum.SortOrder.LayoutOrder
		pL.Padding = UDim.new(0, 4)
		pL.Parent = pickerBox

		local pHead = Instance.new("TextLabel")
		pHead.LayoutOrder = 1
		pHead.Size = UDim2.new(1, 0, 0, 16)
		pHead.BackgroundTransparency = 1
		pHead.Font = F.UI
		pHead.Text = if not isPlaced and freeSlot == nil
			then "Terrain plein · choisis un occupant :"
			elseif isCond then "Socles (⚡ = Arc Conducteur) :"
			else "Choisis un socle :"
		pHead.TextColor3 = C.INK
		pHead.TextSize = 11
		pHead.TextXAlignment = Enum.TextXAlignment.Left
		pHead.ZIndex = 37
		pHead.Parent = pickerBox

		local slotGrid = Instance.new("Frame")
		slotGrid.LayoutOrder = 2
		slotGrid.Size = UDim2.new(1, 0, 0, 0)
		slotGrid.AutomaticSize = Enum.AutomaticSize.Y
		slotGrid.BackgroundTransparency = 1
		slotGrid.ZIndex = 37
		slotGrid.Parent = pickerBox

		local sgL = Instance.new("UIGridLayout")
		sgL.CellSize = UDim2.new(0.5, -3, 0, 32)
		sgL.CellPadding = UDim2.new(0, 5, 0, 5)
		sgL.SortOrder = Enum.SortOrder.LayoutOrder
		sgL.Parent = slotGrid

		for slotIdx = 1, maxSlots do
			local occ = slotOwnerMap[slotIdx]
			local occDef = if occ then GameConfig.SPECIES[occ.speciesId] else nil
			local isHere = (c.slotIndex == slotIdx)
			local makesArc, coversInc = checkSlotArcPreview(c, slotIdx, slotOwnerMap, profile.pendingEggs)

			local lblTxt: string
			local stStyle: string
			if occ and occ.eggId then
				lblTxt = "#" .. slotIdx .. " · Œuf"
				stStyle = "disabled"
			elseif isHere then
				lblTxt = "#" .. tostring(slotIdx) .. " · Ici"
				stStyle = "disabled"
			elseif makesArc and coversInc then
				lblTxt = "#" .. tostring(slotIdx) .. " · ⚡ Arc"
				stStyle = "cta"
			elseif makesArc then
				lblTxt = "#" .. tostring(slotIdx) .. " · ⚡ Paire"
				stStyle = "blue"
			elseif occDef then
				lblTxt = "#" .. tostring(slotIdx) .. " · " .. string.sub(occDef.nameFr, 1, 6)
				stStyle = "ivory"
			else
				lblTxt = "#" .. tostring(slotIdx) .. " · Libre"
				stStyle = "blue"
			end

			UIThemeV3.createButton(slotGrid, {
				name = "Slot_" .. tostring(slotIdx),
				text = lblTxt,
				style = stStyle,
				size = UDim2.fromScale(1, 1),
				layoutOrder = slotIdx,
				textSize = 11,
				cornerRadius = 8,
				zIndex = 38,
				useDisplayFont = false,
				onActivated = function()
					if isHere then
						return
					end
					self.slotPickerOpen = false
					if isPlaced then
						self.callbacks.onMoveCreatureSlot(c.id, slotIdx)
					else
						self.callbacks.onPlaceCreature(c.id, slotIdx)
					end
				end,
			})
		end
	end

	self.invDetailScroll.CanvasPosition = if self.slotPickerOpen then Vector2.new(0, 160) else savedDetailPos
end

----------------------------------------------------------------------
-- RENDU VUE 2 : CARNET (ESPÈCES 4×3 + FICHE IVOIRE) & RECETTES
----------------------------------------------------------------------

function InventoryDexUI:_findOwnedCreatureOfSpecies(speciesId: string): (any?, number)
	local creatures = (self.state and self.state.profile and self.state.profile.creatures) or {}
	local count = 0
	local best: any = nil
	for _, cr in ipairs(creatures) do
		if cr.speciesId == speciesId then
			count += 1
			if not best or (cr.slotIndex ~= nil and best.slotIndex == nil) then
				best = cr
			end
		end
	end
	return best, count
end

function InventoryDexUI:_buildCodexActionForRecipe(recipeId: string): (string, CodexActionPayload)
	local rec = GameConfig.RECIPES[recipeId]
	if not rec then
		return "Au labo", { actionType = "fuse" }
	end
	local act = Guidance.getRecipeAction(self.state, recipeId)
	if act and act.actionType == "fuse" then
		local ap = act.actionPayload or {}
		return "Au labo", {
			actionType = "fuse",
			parentAId = ap.parentAId,
			parentBId = ap.parentBId,
			parentA = rec.parentA,
			parentB = rec.parentB,
			recipeId = rec.id,
		}
	elseif act and act.actionType == "open_inventory" then
		local ap = act.actionPayload or {}
		return "Voir le sac", {
			actionType = "open_inventory",
			focusCreatureId = ap.focusCreatureId,
			parentA = rec.parentA,
			parentB = rec.parentB,
			recipeId = rec.id,
		}
	end

	local targetEgg = (act and act.actionPayload and act.actionPayload.selectEggId)
		or Guidance.findSourceEggForSpecies(rec.parentA)
		or "egg_meadow"
	local shortEgg = if targetEgg == "egg_meadow"
		then "Œuf Clairière"
		elseif targetEgg == "egg_storm" then "Œuf d'Orage"
		else "Œuf Nébuleuse"
	return shortEgg, {
		actionType = "open_shop",
		eggId = targetEgg,
		parentA = rec.parentA,
		parentB = rec.parentB,
		recipeId = rec.id,
	}
end

function InventoryDexUI:_buildCodexActionForSpecies(spId: string, ownedCreature: any?): (string, CodexActionPayload)
	if ownedCreature then
		return "Voir le sac", {
			actionType = "open_inventory",
			focusCreatureId = ownedCreature.id,
		}
	end
	local spDef = GameConfig.SPECIES[spId]
	if not spDef then
		return "Voir les œufs", { actionType = "open_shop", eggId = "egg_meadow" }
	end
	if spDef.sourceType == "egg" then
		local eggLabel = if spDef.sourceId == "egg_meadow"
			then "Œuf Clairière"
			elseif spDef.sourceId == "egg_storm" then "Œuf d'Orage"
			else "Œuf Nébuleuse"
		return eggLabel, {
			actionType = "open_shop",
			eggId = spDef.sourceId,
		}
	end

	local rec = GameConfig.RECIPES[spDef.sourceId]
	if rec then
		return self:_buildCodexActionForRecipe(rec.id)
	end
	return "Voir les œufs", { actionType = "open_shop", eggId = "egg_meadow" }
end

function InventoryDexUI:_renderCodexPage(forceRebuild: boolean)
	local profile = self.state and self.state.profile
	if not profile then
		return
	end

	self:_updateHeaderNavAndTitle()

	local codex = profile.codex or {}
	local discoveredSpecies = codex.discoveredSpecies or {}
	local discoveredRecipes = codex.discoveredRecipes or {}
	local isSp = (self.codexSubTab == "species")

	self.codexSpeciesView.Visible = isSp
	self.codexRecipesScroll.Visible = not isSp

	if isSp then
		self:_renderCodexSpecies(discoveredSpecies, discoveredRecipes, codex.lineageLog or {}, forceRebuild)
	else
		self:_renderCodexRecipes(discoveredSpecies, discoveredRecipes, forceRebuild)
	end
end

function InventoryDexUI:_renderCodexSpecies(
	discoveredSpecies: { [string]: any },
	discoveredRecipes: { [string]: any },
	lineageLog: { [string]: any },
	forceRebuild: boolean
)
	-- Signature de la grille 4×3 des 12 espèces
	local gridSigParts = table.create(#GameConfig.SPECIES_ORDER)
	for idx, spId in ipairs(GameConfig.SPECIES_ORDER) do
		local entry = discoveredSpecies[spId]
		local known = entry ~= nil
		local isNew = known and (self.newSpeciesSet[spId] == true or entry.isNew == true)
		gridSigParts[idx] = spId .. ":" .. (if known then "1" else "0") .. ":" .. (if isNew then "N" else "0")
	end
	local gridSig = table.concat(gridSigParts, ";")

	if forceRebuild or gridSig ~= self.lastCodexGridSig then
		self.lastCodexGridSig = gridSig
		local savedGridPos = self.codexSpGridScroll.CanvasPosition
		clearChildren(self.codexSpGridScroll)
		self.codexTileRefs = {}

		for idx, spId in ipairs(GameConfig.SPECIES_ORDER) do
			local spDef = GameConfig.SPECIES[spId]
			local entry = discoveredSpecies[spId]
			local known = entry ~= nil
			local isSel = (self.selectedSpeciesId == spId)
			local isNew = known and (self.newSpeciesSet[spId] == true or entry.isNew == true)

			local newTagRef: TextLabel? = nil
			local _, faceBtn, tileRef = createV3GridTile(
				self.codexSpGridScroll,
				"CodexSp_" .. spId,
				idx,
				isSel,
				34,
				function()
					self.selectedSpeciesId = spId
					local hadNew = self.newSpeciesSet[spId] == true
					self.newSpeciesSet[spId] = nil
					if newTagRef then
						newTagRef.Visible = false
					end
					self:_refreshCodexSelectionHighlight()
					if hadNew then
						self.lastCodexGridSig = ""
					end
					self:_renderCodexSpeciesDetail(discoveredSpecies, discoveredRecipes, lineageLog, true)
				end
			)
			self.codexTileRefs[spId] = tileRef

			-- Portrait 3D ou silhouette 3D sombre distinctive
			createTransparentPortrait(faceBtn, {
				speciesId = spId,
				silhouette = not known,
				uniformGridScale = true,
				sizeUdim = UDim2.new(1, -6, 1, -20),
				position = UDim2.new(0, 3, 0, 2),
				zIndex = 36,
			})

			if isNew then
				local newTag = Instance.new("TextLabel")
				newTag.Name = "NewBadge"
				newTag.Position = UDim2.new(0, 4, 0, 4)
				newTag.Size = UDim2.fromOffset(48, 15)
				newTag.BackgroundColor3 = C.CTA_BOT
				newTag.BorderSizePixel = 0
				newTag.Font = F.UI
				newTag.Text = "Nouveau"
				newTag.TextColor3 = C.INK
				newTag.TextSize = 9
				newTag.ZIndex = 38
				newTag.Parent = faceBtn
				UIThemeV3.addCorner(newTag, 5)
				UIThemeV3.addBorderStroke(newTag, C.INK, 1.2, 0)
				newTagRef = newTag
			end

			local lbl = Instance.new("TextLabel")
			lbl.AnchorPoint = Vector2.new(0.5, 1)
			lbl.Position = UDim2.new(0.5, 0, 1, -3)
			lbl.Size = UDim2.new(1, -6, 0, 15)
			lbl.BackgroundTransparency = 1
			lbl.Font = F.UI
			lbl.Text = if known then spDef.nameFr else "?"
			lbl.TextColor3 = C.INK
			lbl.TextSize = if known then 11 else 13
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			lbl.TextXAlignment = Enum.TextXAlignment.Center
			lbl.ZIndex = 38
			lbl.Parent = faceBtn
		end

		self.codexSpGridScroll.CanvasPosition = savedGridPos
	else
		self:_refreshCodexSelectionHighlight()
	end

	self:_renderCodexSpeciesDetail(discoveredSpecies, discoveredRecipes, lineageLog, forceRebuild)
end

function InventoryDexUI:_refreshCodexSelectionHighlight()
	for spId, ref in pairs(self.codexTileRefs) do
		setTileSelected(ref, spId == self.selectedSpeciesId)
	end
end

function InventoryDexUI:_renderCodexSpeciesDetail(
	discoveredSpecies: { [string]: any },
	discoveredRecipes: { [string]: any },
	lineageLog: { [string]: any },
	forceRebuild: boolean
)
	local spId = self.selectedSpeciesId or GameConfig.SPECIES_ORDER[1]
	local spDef = GameConfig.SPECIES[spId]
	local entry = discoveredSpecies[spId]
	local known = entry ~= nil
	local ownedCreature, ownedCount = self:_findOwnedCreatureOfSpecies(spId)
	local activePinned = self.state.pinnedRecipeId or self.pinnedRecipeId

	local mutCount = 0
	if known and type(entry.mutationsSeen) == "table" then
		for _ in pairs(entry.mutationsSeen) do
			mutCount += 1
		end
	end
	local detailSig = string.format(
		"%s|%s|%d|%d|%d|%s|%s",
		spId,
		if known then "1" else "0",
		ownedCount,
		if known then (tonumber(entry.count) or 1) else 0,
		mutCount,
		tostring(activePinned or ""),
		tostring(ownedCreature and ownedCreature.id or "")
	)
	if not forceRebuild and detailSig == self.lastCodexDetailSig then
		return
	end
	self.lastCodexDetailSig = detailSig

	local savedDetPos = self.codexSpDetailScroll.CanvasPosition
	clearChildren(self.codexSpDetailScroll)

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Grand portrait 3D ou silhouette
	local portraitHost = Instance.new("Frame")
	portraitHost.LayoutOrder = nextOrder()
	local height = math.clamp(self.stage.AbsoluteSize.Y - 235, 96, 210)
	portraitHost.Size = UDim2.new(1, 0, 0, height)
	portraitHost.BackgroundTransparency = 1
	portraitHost.ZIndex = 36
	portraitHost.Parent = self.codexSpDetailScroll

	createTransparentPortrait(portraitHost, {
		speciesId = spId,
		silhouette = not known,
		sizeUdim = UDim2.fromScale(1, 1),
		zIndex = 36,
		spin = known and not self.state.profile.settings.reducedMotion,
	})

	-- Nom (ou "À découvrir")
	local titleLbl = Instance.new("TextLabel")
	titleLbl.LayoutOrder = nextOrder()
	titleLbl.Size = UDim2.new(1, 0, 0, 24)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = F.DISPLAY
	titleLbl.Text = if known then spDef.nameFr else "À découvrir"
	titleLbl.TextColor3 = C.INK
	titleLbl.TextSize = 20
	titleLbl.ZIndex = 36
	titleLbl.Parent = self.codexSpDetailScroll

	-- Distinction claire : Possédé vs Déjà découvert vs Non découvert
	local statusText: string
	local statusColor: Color3
	if ownedCount > 0 then
		statusText = if ownedCount > 1 then string.format("Possédé (×%d)", ownedCount) else "Possédé"
		statusColor = C.GREEN_OK
	elseif known then
		statusText = "Déjà découvert"
		statusColor = C.DISABLED_INK
	else
		statusText = getCategoryLabel(spDef.category)
		statusColor = C.DISABLED_INK
	end

	local statusLbl = Instance.new("TextLabel")
	statusLbl.LayoutOrder = nextOrder()
	statusLbl.Size = UDim2.new(1, 0, 0, 18)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = F.UI
	statusLbl.Text = statusText
	statusLbl.TextColor3 = statusColor
	statusLbl.TextScaled = true
	statusLbl.ZIndex = 36
	statusLbl.Parent = self.codexSpDetailScroll
	local stc = Instance.new("UITextSizeConstraint")
	stc.MinTextSize = 11
	stc.MaxTextSize = 12
	stc.Parent = statusLbl

	-- Bouton d'action principal bleu clair ou ivoire (style Planche.png cadre 7)
	local actLabel, actPayload = self:_buildCodexActionForSpecies(spId, ownedCreature)
	UIThemeV3.createButton(self.codexSpDetailScroll, {
		name = "CodexPrimaryActionBtn",
		text = actLabel,
		style = if ownedCount > 0 then "ivory" else "blue",
		size = UDim2.new(1, 0, 0, 38),
		layoutOrder = nextOrder(),
		textSize = 14,
		cornerRadius = 11,
		zIndex = 36,
		useDisplayFont = false,
		onActivated = function()
			if self.callbacks.onFollowCodexAction then
				self.callbacks.onFollowCodexAction(actPayload)
			end
		end,
	})

	-- Bouton Épingler si espèce issue d'une recette non découverte
	if spDef.sourceType == "recipe" and GameConfig.RECIPES[spDef.sourceId] and not discoveredRecipes[spDef.sourceId] then
		local recId = spDef.sourceId
		local isPinned = (activePinned == recId)
		UIThemeV3.createButton(self.codexSpDetailScroll, {
			name = "CodexPinBtn",
			text = if isPinned then "Épinglée ✓" else "Épingler",
			style = if isPinned then "cta" else "ivory",
			size = UDim2.new(1, 0, 0, 34),
			layoutOrder = nextOrder(),
			textSize = 13,
			cornerRadius = 10,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				local nextPin: string? = if isPinned then nil else recId
				self.pinnedRecipeId = nextPin
				if self.callbacks.onPinRecipe then
					self.callbacks.onPinRecipe(nextPin)
				end
				self.lastCodexDetailSig = ""
				self:_renderCodexPage(false)
			end,
		})
	end

	local details = Instance.new("Frame")
	details.Name = "SpeciesDetails"
	details.BackgroundTransparency = 1
	details.Size = UDim2.fromScale(1, 0)
	details.AutomaticSize = Enum.AutomaticSize.Y
	details.Visible = false
	details.ZIndex = 36
	local stack = Instance.new("UIListLayout")
	stack.SortOrder = Enum.SortOrder.LayoutOrder
	stack.Padding = UDim.new(0, 6)
	stack.Parent = details
	local caption = if known then "Fiche complète" else "Indice"
	local toggle: UIThemeV3.V3ButtonHandle
	toggle = UIThemeV3.createButton(self.codexSpDetailScroll, {
		name = "ToggleDetails",
		text = caption,
		style = "ivory",
		size = UDim2.new(1, 0, 0, 36),
		textSize = 14,
		layoutOrder = nextOrder(),
		zIndex = 36,
		onActivated = function()
			details.Visible = not details.Visible
			local scroll = self.codexSpDetailScroll
			task.defer(function()
				if details.Parent then
					scroll.CanvasPosition = Vector2.new(0, if details.Visible then details.AbsoluteSize.Y else 0)
				end
			end)
			toggle.setText(if details.Visible then "Masquer" else caption)
		end,
	})
	details.LayoutOrder = nextOrder()
	details.Parent = self.codexSpDetailScroll

	-- Description ou indice (ne dévoile jamais la combinaison exacte d'une recette secrète !)
	local descLbl = Instance.new("TextLabel")
	descLbl.LayoutOrder = nextOrder()
	descLbl.Size = UDim2.new(1, 0, 0, 0)
	descLbl.AutomaticSize = Enum.AutomaticSize.Y
	descLbl.BackgroundColor3 = C.IVORY_SOFT
	descLbl.BorderSizePixel = 0
	descLbl.Font = F.BODY
	descLbl.Text = if known then spDef.description else spDef.loreHint
	descLbl.TextColor3 = C.INK
	descLbl.TextSize = 12
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.ZIndex = 36
	descLbl.Parent = details
	UIThemeV3.addCorner(descLbl, 9)
	local dp = Instance.new("UIPadding")
	dp.PaddingLeft = UDim.new(0, 8)
	dp.PaddingRight = UDim.new(0, 8)
	dp.PaddingTop = UDim.new(0, 6)
	dp.PaddingBottom = UDim.new(0, 6)
	dp.Parent = descLbl

	-- Records réels, mutations vues & lignée si connue (zéro code interne)
	if known then
		local seenMuts = {}
		local mSeenMap = entry.mutationsSeen or {}
		for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
			if mSeenMap[mId] then
				table.insert(seenMuts, mId)
			end
		end

		local sizeNames = {}
		local sSeenMap = entry.sizesSeen or {}
		for _, szId in ipairs(GameConfig.SIZE_ORDER) do
			if sSeenMap[szId] then
				table.insert(sizeNames, GameConfig.SIZES[szId].nameFr)
			end
		end

		local recLbl = Instance.new("TextLabel")
		recLbl.LayoutOrder = nextOrder()
		recLbl.Size = UDim2.new(1, 0, 0, 0)
		recLbl.AutomaticSize = Enum.AutomaticSize.Y
		recLbl.BackgroundTransparency = 1
		recLbl.Font = F.BODY
		recLbl.Text = string.format(
			"Base : +%s/s%s\nObtenus : %d · Max : G%d\nTailles : %s",
			spDef.baseCoinsPerSec,
			if spDef.isConductive then " · Conducteur" else "",
			tonumber(entry.count) or 1,
			tonumber(entry.highestGeneration) or 1,
			if #sizeNames > 0 then table.concat(sizeNames, ", ") else "Normale"
		)
		recLbl.TextColor3 = C.DISABLED_INK
		recLbl.TextSize = 11
		recLbl.TextWrapped = true
		recLbl.TextXAlignment = Enum.TextXAlignment.Left
		recLbl.ZIndex = 36
		recLbl.Parent = details
		local pad = Instance.new("UIPadding", recLbl)
		pad.PaddingLeft = UDim.new(0, 19)
		local coin = UIThemeV3.createPictogram(recLbl, "coin", 14, 37)
		coin.Position = UDim2.fromOffset(-18, 0)

		if #seenMuts > 0 then
			local mBox = Instance.new("Frame")
			mBox.LayoutOrder = nextOrder()
			mBox.Size = UDim2.new(1, 0, 0, 0)
			mBox.AutomaticSize = Enum.AutomaticSize.Y
			mBox.BackgroundTransparency = 1
			mBox.ZIndex = 36
			mBox.Parent = details
			local mb = PortraitReveal.createMutationBadges(mBox, seenMuts, nil, true)
			if mb then
				mb.ZIndex = 37
			end
		end

		local linMatches = {}
		for _, d in pairs(lineageLog) do
			if d.speciesId == spId then
				table.insert(linMatches, d)
			end
		end
		table.sort(linMatches, function(a, b)
			return (tonumber(a.createdAt) or 0) > (tonumber(b.createdAt) or 0)
		end)

		if #linMatches > 0 then
			local linHead = Instance.new("TextLabel")
			linHead.LayoutOrder = nextOrder()
			linHead.Size = UDim2.new(1, 0, 0, 16)
			linHead.BackgroundTransparency = 1
			linHead.Font = F.UI
			linHead.Text = "Lignée récente :"
			linHead.TextColor3 = C.INK
			linHead.TextSize = 11
			linHead.TextXAlignment = Enum.TextXAlignment.Left
			linHead.ZIndex = 36
			linHead.Parent = details

			for i = 1, math.min(#linMatches, 3) do
				local d = linMatches[i]
				local pSp = d.parentSpecies or {}
				local pA = if pSp[1] and GameConfig.SPECIES[pSp[1]] then GameConfig.SPECIES[pSp[1]].nameFr else "?"
				local pB = if pSp[2] and GameConfig.SPECIES[pSp[2]] then GameConfig.SPECIES[pSp[2]].nameFr else "?"
				local row = Instance.new("TextLabel")
				row.LayoutOrder = nextOrder()
				row.Size = UDim2.new(1, 0, 0, 18)
				row.BackgroundTransparency = 1
				row.Font = F.BODY
				row.Text = string.format("G%d · %s × %s", tonumber(d.generation) or 2, pA, pB)
				row.TextColor3 = C.DISABLED_INK
				row.TextSize = 11
				row.TextXAlignment = Enum.TextXAlignment.Left
				row.ZIndex = 36
				row.Parent = details
			end
		end
	end

	self.codexSpDetailScroll.CanvasPosition = savedDetPos
end

local clues: { [string]: string } = {
	brindille = "Feuille",
	braison = "Braise",
	voltine = "Éclair",
	ferroc = "Métal",
	givreau = "Glace",
	lumelle = "Lune",
	pinflamme = "Hybride de feu",
	sylvamp = "Arbre",
	vapeurix = "Vapeur",
}

function InventoryDexUI:_renderCodexRecipes(
	discoveredSpecies: { [string]: any },
	discoveredRecipes: { [string]: any },
	forceRebuild: boolean
)
	local creatures = (self.state.profile and self.state.profile.creatures) or {}
	local activePinned = self.state.pinnedRecipeId or self.pinnedRecipeId

	local function countSpeciesOwned(spId: string): (number, number)
		local unlocked, locked = 0, 0
		for _, c in ipairs(creatures) do
			if c.speciesId == spId then
				if c.locked == true then
					locked += 1
				else
					unlocked += 1
				end
			end
		end
		return unlocked, locked
	end

	-- Signature des 6 recettes pour éviter de reconstruire les Viewports sur tick pièces
	local sigParts = { tostring(activePinned or "") }
	for _, recId in ipairs(GameConfig.RECIPE_ORDER) do
		local rec = GameConfig.RECIPES[recId]
		local unA, lkA = countSpeciesOwned(rec.parentA)
		local unB, lkB = countSpeciesOwned(rec.parentB)
		table.insert(sigParts, string.format(
			"%s:%s:%s:%s:%s:%d:%d:%d:%d",
			recId,
			if discoveredRecipes[recId] then "1" else "0",
			if discoveredSpecies[rec.parentA] then "1" else "0",
			if discoveredSpecies[rec.parentB] then "1" else "0",
			if discoveredSpecies[rec.resultSpeciesId] then "1" else "0",
			unA,
			lkA,
			unB,
			lkB
		))
	end
	local sig = table.concat(sigParts, ";")
	if not forceRebuild and sig == self.lastRecipesSig then
		return
	end
	self.lastRecipesSig = sig

	local savedPos = self.codexRecipesScroll.CanvasPosition
	clearChildren(self.codexRecipesScroll)

	for idx, recId in ipairs(GameConfig.RECIPE_ORDER) do
		local rec = GameConfig.RECIPES[recId]
		local isDiscovered = discoveredRecipes[recId] == true
		local spA = GameConfig.SPECIES[rec.parentA]
		local spB = GameConfig.SPECIES[rec.parentB]
		local spRes = GameConfig.SPECIES[rec.resultSpeciesId]
		local knownA = discoveredSpecies[rec.parentA] ~= nil
		local knownB = discoveredSpecies[rec.parentB] ~= nil
		local knownRes = discoveredSpecies[rec.resultSpeciesId] ~= nil

		local unA, lkA = countSpeciesOwned(rec.parentA)
		local unB, lkB = countSpeciesOwned(rec.parentB)
		local isReady = (unA >= 1 and unB >= 1)
		local hasBothLocked = (not isReady) and ((unA + lkA) >= 1 and (unB + lkB) >= 1)
		local isPinned = (activePinned == recId)

		local statusText: string
		local statusColor: Color3
		if isDiscovered then
			statusText = "Découverte"
			statusColor = C.GREEN_OK
		elseif isReady then
			statusText = "Prête"
			statusColor = C.CTA_BOT
		elseif hasBothLocked then
			statusText = "Parent protégé"
			statusColor = C.CORAL_WARN
		else
			statusText = if (unA + lkA) == 0 and (unB + lkB) == 0 then "0/2 parents" else "1/2 parents"
			statusColor = C.DISABLED_INK
		end

		local card = Instance.new("Frame")
		card.Name = "Recipe_" .. recId
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = C.IVORY_BOX
		card.BorderSizePixel = 0
		card.ZIndex = 34
		card.Parent = self.codexRecipesScroll
		UIThemeV3.addCorner(card, 14)
		UIThemeV3.addBorderStroke(card, if isPinned then C.CTA_BOT else C.INK, if isPinned then 3 else 2.4, 0)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.PaddingTop = UDim.new(0, 8)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.Parent = card

		local cL = Instance.new("UIListLayout")
		cL.FillDirection = Enum.FillDirection.Vertical
		cL.SortOrder = Enum.SortOrder.LayoutOrder
		cL.Padding = UDim.new(0, 6)
		cL.Parent = card

		local topRow = Instance.new("Frame")
		topRow.LayoutOrder = 1
		topRow.Size = UDim2.new(1, 0, 0, 52)
		topRow.BackgroundTransparency = 1
		topRow.ZIndex = 35
		topRow.Parent = card

		-- Portraits des parents + résultat (silhouettes si inconnus)
		local function makeMiniTile(posX: number, speciesId: string, silhouette: boolean)
			local box = Instance.new("Frame")
			box.Position = UDim2.new(0, posX, 0, 2)
			box.Size = UDim2.fromOffset(48, 48)
			box.BackgroundColor3 = C.WHITE
			box.BorderSizePixel = 0
			box.ZIndex = 36
			box.Parent = topRow
			UIThemeV3.addCorner(box, 9)
			UIThemeV3.addBorderStroke(box, C.INK, 1.8, 0)
			UIThemeV3.addGradient(box, C.TILE_TOP, C.TILE_BOT, 90)
			createTransparentPortrait(box, {
				speciesId = speciesId,
				silhouette = silhouette,
				uniformGridScale = true,
				sizeUdim = UDim2.fromScale(1, 1),
				zIndex = 37,
			})
		end

		makeMiniTile(0, rec.parentA, not knownA)

		local plusLbl = Instance.new("TextLabel")
		plusLbl.Position = UDim2.new(0, 50, 0, 0)
		plusLbl.Size = UDim2.fromOffset(18, 52)
		plusLbl.BackgroundTransparency = 1
		plusLbl.Font = F.DISPLAY
		plusLbl.Text = "+"
		plusLbl.TextColor3 = C.INK
		plusLbl.TextSize = 18
		plusLbl.ZIndex = 36
		plusLbl.Parent = topRow

		makeMiniTile(70, rec.parentB, not knownB)

		local arrowLbl = Instance.new("TextLabel")
		arrowLbl.Position = UDim2.new(0, 120, 0, 0)
		arrowLbl.Size = UDim2.fromOffset(22, 52)
		arrowLbl.BackgroundTransparency = 1
		arrowLbl.Font = F.DISPLAY
		arrowLbl.Text = "→"
		arrowLbl.TextColor3 = C.INK
		arrowLbl.TextSize = 18
		arrowLbl.ZIndex = 36
		arrowLbl.Parent = topRow

		makeMiniTile(144, rec.resultSpeciesId, not knownRes)

		local textCol = Instance.new("Frame")
		textCol.Position = UDim2.new(0, 202, 0, 2)
		textCol.Size = UDim2.new(1, -202, 1, -2)
		textCol.BackgroundTransparency = 1
		textCol.ZIndex = 35
		textCol.Parent = topRow

		local recName = Instance.new("TextLabel")
		recName.Size = UDim2.new(1, -110, 0, 22)
		recName.BackgroundTransparency = 1
		recName.Font = F.DISPLAY
		recName.Text = if knownRes then spRes.nameFr else ("Hybride niv. " .. tostring(rec.tier))
		recName.TextColor3 = C.INK
		recName.TextSize = 16
		recName.TextTruncate = Enum.TextTruncate.AtEnd
		recName.TextXAlignment = Enum.TextXAlignment.Left
		recName.ZIndex = 36
		recName.Parent = textCol

		local stLbl = Instance.new("TextLabel")
		stLbl.AnchorPoint = Vector2.new(1, 0)
		stLbl.Position = UDim2.new(1, 0, 0, 2)
		stLbl.Size = UDim2.fromOffset(106, 20)
		stLbl.BackgroundTransparency = 1
		stLbl.Font = F.UI
		stLbl.Text = statusText
		stLbl.TextColor3 = statusColor
		stLbl.TextSize = 12
		stLbl.TextXAlignment = Enum.TextXAlignment.Right
		stLbl.ZIndex = 36
		stLbl.Parent = textCol

		local pairTxt = Instance.new("TextLabel")
		pairTxt.Position = UDim2.new(0, 0, 0, 24)
		pairTxt.Size = UDim2.new(1, 0, 0, 26)
		pairTxt.BackgroundTransparency = 1
		pairTxt.Font = F.UI
		pairTxt.Text = if isDiscovered or (knownA and knownB)
			then string.format(
				"%s + %s (%d %%)",
				if knownA then spA.nameFr else "?",
				if knownB then spB.nameFr else "?",
				math.floor(rec.targetWeightBps / 100)
			)
			else (if knownA then spA.nameFr else clues[rec.parentA] or "?").." + "..(if knownB then spB.nameFr else clues[rec.parentB] or "?")
		pairTxt.TextColor3 = C.DISABLED_INK
		pairTxt.TextSize = 12
		pairTxt.TextWrapped = true
		pairTxt.TextXAlignment = Enum.TextXAlignment.Left
		pairTxt.ZIndex = 36
		pairTxt.Parent = textCol

		local btnRow = Instance.new("Frame")
		btnRow.LayoutOrder = 2
		btnRow.Size = UDim2.new(1, 0, 0, 38)
		btnRow.BackgroundTransparency = 1
		btnRow.ZIndex = 35
		btnRow.Parent = card

		local bL = Instance.new("UIListLayout")
		bL.FillDirection = Enum.FillDirection.Horizontal
		bL.SortOrder = Enum.SortOrder.LayoutOrder
		bL.Padding = UDim.new(0, 8)
		bL.Parent = btnRow

		UIThemeV3.createButton(btnRow, {
			name = "Pin_" .. recId,
			text = if isPinned then "Épinglée ✓" else "Épingler",
			style = if isPinned then "cta" else "ivory",
			size = UDim2.new(0.42, -4, 1, 0),
			layoutOrder = 1,
			textSize = 13,
			cornerRadius = 10,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				local nextPin: string? = if isPinned then nil else recId
				self.pinnedRecipeId = nextPin
				if self.callbacks.onPinRecipe then
					self.callbacks.onPinRecipe(nextPin)
				end
				self.lastRecipesSig = ""
				self:_renderCodexPage(false)
			end,
		})

		local actLabel, actPayload = self:_buildCodexActionForRecipe(recId)
		UIThemeV3.createButton(btnRow, {
			name = "Go_" .. recId,
			text = actLabel,
			style = if isReady then "cta" else "blue",
			size = UDim2.new(0.58, -4, 1, 0),
			layoutOrder = 2,
			textSize = 13,
			cornerRadius = 10,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				if self.callbacks.onFollowCodexAction then
					self.callbacks.onFollowCodexAction(actPayload)
				end
			end,
		})
	end

	self.codexRecipesScroll.CanvasPosition = savedPos
end

----------------------------------------------------------------------
-- RENDU VUE 3 : VOISINS & INSPECTION LECTURE SEULE (FICHE DROITE)
----------------------------------------------------------------------

function InventoryDexUI:_collectNeighbors(): { { userId: number, name: string, plotIndex: number?, placedCount: number?, weather: string? } }
	local neighborMap: { [number]: { userId: number, name: string, plotIndex: number?, placedCount: number?, weather: string? } } = {}
	for _, n in ipairs((self.state and (self.state.neighbors or self.state.plots)) or {}) do
		local uid = tonumber(n.ownerUserId or n.userId)
		if uid and uid ~= 0 and uid ~= LocalPlayer.UserId then
			neighborMap[uid] = {
				userId = uid,
				name = tostring(n.ownerName or n.displayName or ("Joueur " .. tostring(uid))),
				plotIndex = tonumber(n.plotIndex),
				placedCount = tonumber(n.placedCount),
				weather = n.effectiveWeather,
			}
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.UserId ~= LocalPlayer.UserId and not neighborMap[plr.UserId] then
			neighborMap[plr.UserId] = {
				userId = plr.UserId,
				name = plr.DisplayName or plr.Name,
				plotIndex = nil,
				placedCount = nil,
				weather = nil,
			}
		end
	end
	local list = {}
	for _, entry in pairs(neighborMap) do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		return a.userId < b.userId
	end)
	return list
end

function InventoryDexUI:_renderNeighborsPage(forceRebuild: boolean)
	self:_updateHeaderNavAndTitle()

	local neighbors = self:_collectNeighbors()
	local insp = self.inspectedNeighborData

	-- État vide court si serveur solitaire et aucune inspection active
	if #neighbors == 0 and insp == nil then
		self.neighborsLeftScroll.Visible = false
		self.neighborsRightBox.Visible = false
		self.neighborsEmptyCard.Visible = true
		return
	end

	self.neighborsEmptyCard.Visible = false
	self.neighborsLeftScroll.Visible = true
	self.neighborsRightBox.Visible = true

	local inspSig = if insp == nil
		then "NONE"
		elseif insp.loading then "LOADING"
		elseif insp.errorMsg then "ERR:" .. tostring(insp.errorMsg)
		else tostring(insp.ownerUserId or insp.userId or insp.plotIndex or "OK") .. ":" .. tostring(#(insp.placedCreatures or insp.creatures or {}))
	local sigParts = { inspSig, tostring(self.focusedNeighborCreatureId or "") }
	for _, nb in ipairs(neighbors) do
		table.insert(sigParts, string.format("%d:%s:%s", nb.userId, tostring(nb.placedCount or 0), tostring(nb.weather or "")))
	end
	local sig = table.concat(sigParts, ";")
	if not forceRebuild and sig == self.lastNeighborsSig then
		return
	end
	self.lastNeighborsSig = sig

	local savedLeftPos = self.neighborsLeftScroll.CanvasPosition
	clearChildren(self.neighborsLeftScroll)
	self.neighborTileRefs = {}

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Si un terrain voisin est inspecté : grille de ses créatures à gauche + fiche lecture seule à droite
	local selectedNeighborCreature: any = nil
	if insp and not insp.loading and not insp.errorMsg then
		local placed = table.clone(insp.placedCreatures or insp.creatures or {})
		table.sort(placed, function(a, b)
			return (tonumber(a.slotIndex) or 99) < (tonumber(b.slotIndex) or 99)
		end)

		if self.focusedNeighborCreatureId ~= nil then
			for _, cr in ipairs(placed) do
				if cr.id == self.focusedNeighborCreatureId then
					selectedNeighborCreature = cr
					break
				end
			end
		end
		if not selectedNeighborCreature and #placed > 0 then
			selectedNeighborCreature = placed[1]
			self.focusedNeighborCreatureId = selectedNeighborCreature.id
		end

		local ownerName = tostring(insp.ownerName or insp.displayName or "Voisin")
		local wDef = GameConfig.WEATHER[tostring(insp.effectiveWeather or "clear")] or GameConfig.WEATHER.clear
		local spDisc = tonumber(insp.discoveredSpeciesCount)
		local metaTxt = if spDisc ~= nil
			then string.format("%s · Carnet %d/12 · %s", ownerName, spDisc, wDef.nameFr)
			else string.format("%s · %s", ownerName, wDef.nameFr)

		local headerRow = Instance.new("Frame")
		headerRow.LayoutOrder = nextOrder()
		headerRow.Size = UDim2.new(1, 0, 0, 32)
		headerRow.BackgroundTransparency = 1
		headerRow.ZIndex = 34
		headerRow.Parent = self.neighborsLeftScroll

		local hPill, _ = UIThemeV3.createPillTag(headerRow, {
			name = "NeighborMetaPill",
			text = metaTxt,
			style = "notice",
			position = UDim2.new(0, 0, 0.5, 0),
			anchorPoint = Vector2.new(0, 0.5),
			textSize = 12,
			zIndex = 35,
			minWidth = 140,
		})
		hPill.Size = UDim2.fromOffset(140, 28)

		if #neighbors > 0 then
			UIThemeV3.createButton(headerRow, {
				name = "CloseInspectionBtn",
				text = "Voisins",
				style = "ivory",
				size = UDim2.fromOffset(74, 28),
				position = UDim2.new(1, 0, 0.5, 0),
				anchorPoint = Vector2.new(1, 0.5),
				textSize = 11,
				cornerRadius = 8,
				zIndex = 35,
				useDisplayFont = false,
				onActivated = function()
					self.inspectedNeighborData = nil
					self.focusedNeighborCreatureId = nil
					self.lastNeighborsSig = ""
					self:_renderNeighborsPage(true)
				end,
			})
		end

		if #placed == 0 then
			local none = Instance.new("TextLabel")
			none.LayoutOrder = nextOrder()
			none.Size = UDim2.new(1, 0, 0, 48)
			none.BackgroundTransparency = 1
			none.Font = F.UI
			none.Text = "Aucune créature placée sur ce terrain."
			none.TextColor3 = C.WHITE
			none.TextSize = 13
			none.ZIndex = 34
			none.Parent = self.neighborsLeftScroll
		else
			local gridBox = Instance.new("Frame")
			gridBox.LayoutOrder = nextOrder()
			gridBox.Size = UDim2.new(1, 0, 0, 0)
			gridBox.AutomaticSize = Enum.AutomaticSize.Y
			gridBox.BackgroundTransparency = 1
			gridBox.ZIndex = 34
			gridBox.Parent = self.neighborsLeftScroll

			local gL = Instance.new("UIGridLayout")
			gL.CellSize = UDim2.new(0.25, -6, 0, 78)
			gL.CellPadding = UDim2.new(0, 6, 0, 7)
			gL.SortOrder = Enum.SortOrder.LayoutOrder
			gL.Parent = gridBox

			for idx, cr in ipairs(placed) do
				local sp = GameConfig.SPECIES[cr.speciesId]
				local isSel = (selectedNeighborCreature ~= nil and cr.id == selectedNeighborCreature.id)
				local _, faceBtn, tileRef = createV3GridTile(
					gridBox,
					"NbCell_" .. tostring(cr.id),
					idx,
					isSel,
					35,
					function()
						self.focusedNeighborCreatureId = cr.id
						for idKey, ref in pairs(self.neighborTileRefs) do
							setTileSelected(ref, idKey == cr.id)
						end
						self:_renderNeighborDetailCard(insp, cr)
					end
				)
				self.neighborTileRefs[cr.id] = tileRef

				createTransparentPortrait(faceBtn, {
					speciesId = cr.speciesId,
					mutations = cr.mutations,
					size = cr.size,
					uniformGridScale = true,
					sizeUdim = UDim2.new(1, -6, 1, -20),
					position = UDim2.new(0, 3, 0, 2),
					zIndex = 37,
				})

				local lbl = Instance.new("TextLabel")
				lbl.AnchorPoint = Vector2.new(0.5, 1)
				lbl.Position = UDim2.new(0.5, 0, 1, -3)
				lbl.Size = UDim2.new(1, -6, 0, 15)
				lbl.BackgroundTransparency = 1
				lbl.Font = F.UI
				lbl.Text = if sp then sp.nameFr else tostring(cr.speciesId)
				lbl.TextColor3 = C.INK
				lbl.TextSize = 11
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.ZIndex = 38
				lbl.Parent = faceBtn
			end
		end
	else
		-- Liste des terrains voisins sur le serveur
		for _, nb in ipairs(neighbors) do
			local card = Instance.new("Frame")
			card.LayoutOrder = nextOrder()
			card.Size = UDim2.new(1, 0, 0, 62)
			card.BackgroundColor3 = C.IVORY_BOX
			card.BorderSizePixel = 0
			card.ZIndex = 34
			card.Parent = self.neighborsLeftScroll
			UIThemeV3.addCorner(card, 13)
			UIThemeV3.addBorderStroke(card, C.INK, 2.2, 0)

			local wDef = if nb.weather then GameConfig.WEATHER[nb.weather] else nil
			local meta = if nb.plotIndex then ("Terrain #" .. tostring(nb.plotIndex)) else "En jeu"
			if nb.placedCount ~= nil then
				meta ..= " · " .. tostring(nb.placedCount) .. " monstres"
			end
			if wDef then
				meta ..= " · " .. wDef.nameFr
			end

			local lbl = Instance.new("TextLabel")
			lbl.Position = UDim2.new(0, 12, 0, 6)
			lbl.Size = UDim2.new(1, -184, 1, -12)
			lbl.BackgroundTransparency = 1
			lbl.Font = F.UI
			lbl.Text = nb.name .. "\n" .. meta
			lbl.TextColor3 = C.INK
			lbl.TextSize = 12
			lbl.TextWrapped = true
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.ZIndex = 35
			lbl.Parent = card

			UIThemeV3.createButton(card, {
				name = "Visit_" .. tostring(nb.userId),
				text = "Visiter",
				style = "blue",
				size = UDim2.fromOffset(78, 36),
				position = UDim2.new(1, -92, 0.5, 0),
				anchorPoint = Vector2.new(1, 0.5),
				textSize = 12,
				cornerRadius = 10,
				zIndex = 35,
				useDisplayFont = false,
				onActivated = function()
					self:close()
					self.callbacks.onVisitPlot(nb.plotIndex or 1, nb.userId)
				end,
			})

			UIThemeV3.createButton(card, {
				name = "Inspect_" .. tostring(nb.userId),
				text = "Voir",
				style = "cta",
				size = UDim2.fromOffset(76, 36),
				position = UDim2.new(1, -8, 0.5, 0),
				anchorPoint = Vector2.new(1, 0.5),
				textSize = 12,
				cornerRadius = 10,
				zIndex = 35,
				useDisplayFont = false,
				onActivated = function()
					self.focusedNeighborCreatureId = nil
					self:_loadNeighborInspection(nb.userId)
				end,
			})
		end
	end

	self.neighborsLeftScroll.CanvasPosition = savedLeftPos
	self:_renderNeighborDetailCard(insp, selectedNeighborCreature)
end

function InventoryDexUI:_renderNeighborDetailCard(insp: any, selectedCreature: any?)
	clearChildren(self.neighborsRightScroll)

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	if not insp then
		local hint = Instance.new("TextLabel")
		hint.LayoutOrder = nextOrder()
		hint.Size = UDim2.new(1, 0, 0, 72)
		hint.BackgroundTransparency = 1
		hint.Font = F.BODY
		hint.Text = "Choisis un voisin."
		hint.TextColor3 = C.DISABLED_INK
		hint.TextSize = 13
		hint.TextWrapped = true
		hint.ZIndex = 36
		hint.Parent = self.neighborsRightScroll

		UIThemeV3.createButton(self.neighborsRightScroll, {
			name = "NeighborHomeBtn",
			text = "Chez moi",
			style = "blue",
			size = UDim2.new(1, 0, 0, 38),
			layoutOrder = nextOrder(),
			textSize = 14,
			cornerRadius = 11,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				self:close()
				if self.callbacks.onReturnHome then
					self.callbacks.onReturnHome()
				end
			end,
		})
		return
	end

	if insp.loading then
		local ld = Instance.new("TextLabel")
		ld.LayoutOrder = nextOrder()
		ld.Size = UDim2.new(1, 0, 0, 48)
		ld.BackgroundTransparency = 1
		ld.Font = F.UI
		ld.Text = "Chargement du terrain…"
		ld.TextColor3 = C.INK
		ld.TextSize = 13
		ld.ZIndex = 36
		ld.Parent = self.neighborsRightScroll
		return
	end

	if insp.errorMsg then
		local er = Instance.new("TextLabel")
		er.LayoutOrder = nextOrder()
		er.Size = UDim2.new(1, 0, 0, 56)
		er.BackgroundTransparency = 1
		er.Font = F.UI
		er.Text = tostring(insp.errorMsg)
		er.TextColor3 = C.CORAL_WARN
		er.TextSize = 13
		er.TextWrapped = true
		er.ZIndex = 36
		er.Parent = self.neighborsRightScroll
	elseif selectedCreature then
		local sp = GameConfig.SPECIES[selectedCreature.speciesId]
		local sz = GameConfig.SIZES[selectedCreature.size or "Normal"]

		local portraitHost = Instance.new("Frame")
		portraitHost.LayoutOrder = nextOrder()
		local height = math.clamp(self.stage.AbsoluteSize.Y - 235, 96, 210)
		portraitHost.Size = UDim2.new(1, 0, 0, height)
		portraitHost.BackgroundTransparency = 1
		portraitHost.ZIndex = 36
		portraitHost.Parent = self.neighborsRightScroll

		createTransparentPortrait(portraitHost, {
			speciesId = selectedCreature.speciesId,
			mutations = selectedCreature.mutations,
			size = selectedCreature.size,
			uniformGridScale = false,
			sizeUdim = UDim2.fromScale(1, 1),
			zIndex = 36,
			spin = not self.state.profile.settings.reducedMotion,
		})

		local nameLbl = Instance.new("TextLabel")
		nameLbl.LayoutOrder = nextOrder()
		nameLbl.Size = UDim2.new(1, 0, 0, 24)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = F.DISPLAY
		nameLbl.Text = if sp then sp.nameFr else tostring(selectedCreature.speciesId)
		nameLbl.TextColor3 = C.INK
		nameLbl.TextSize = 20
		nameLbl.ZIndex = 36
		nameLbl.Parent = self.neighborsRightScroll

		local subLbl = Instance.new("TextLabel")
		subLbl.LayoutOrder = nextOrder()
		subLbl.Size = UDim2.new(1, 0, 0, 18)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = F.UI
		subLbl.Text = string.format(
			"%s · G%d · Lecture seule",
			if sz then sz.nameFr else "Normale",
			tonumber(selectedCreature.generation) or 1
		)
		subLbl.TextColor3 = C.DISABLED_INK
		subLbl.TextSize = 11
		subLbl.ZIndex = 36
		subLbl.Parent = self.neighborsRightScroll

		if (selectedCreature.mutations and #selectedCreature.mutations > 0) or (selectedCreature.size and selectedCreature.size ~= "Normal") then
			local mutHost = Instance.new("Frame")
			mutHost.LayoutOrder = nextOrder()
			mutHost.Size = UDim2.new(1, 0, 0, 0)
			mutHost.AutomaticSize = Enum.AutomaticSize.Y
			mutHost.BackgroundTransparency = 1
			mutHost.ZIndex = 36
			mutHost.Parent = self.neighborsRightScroll
			local mb = PortraitReveal.createMutationBadges(mutHost, selectedCreature.mutations or {}, selectedCreature.size, true)
			if mb then
				mb.ZIndex = 37
				local bLayout = mb:FindFirstChildOfClass("UIListLayout")
				if bLayout then
					bLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
				end
			end
		end

		if selectedCreature.parentSpecies and #selectedCreature.parentSpecies == 2 then
			local p1 = GameConfig.SPECIES[selectedCreature.parentSpecies[1]]
			local p2 = GameConfig.SPECIES[selectedCreature.parentSpecies[2]]
			local linLbl = Instance.new("TextLabel")
			linLbl.LayoutOrder = 100
			linLbl.Size = UDim2.new(1, 0, 0, 16)
			linLbl.BackgroundTransparency = 1
			linLbl.Font = F.BODY
			linLbl.Text = string.format(
				"Lignée : %s × %s",
				if p1 then p1.nameFr else tostring(selectedCreature.parentSpecies[1]),
				if p2 then p2.nameFr else tostring(selectedCreature.parentSpecies[2])
			)
			linLbl.TextColor3 = C.DISABLED_INK
			linLbl.TextSize = 11
			linLbl.ZIndex = 36
			linLbl.Parent = self.neighborsRightScroll
		end

		UIThemeV3.createButton(self.neighborsRightScroll, {
			name = "AdmireBtn",
			text = "Admirer",
			style = "cta",
			size = UDim2.new(1, 0, 0, 38),
			layoutOrder = nextOrder(),
			textSize = 14,
			cornerRadius = 11,
			zIndex = 36,
			useDisplayFont = false,
			onActivated = function()
				local now = os.clock()
				if now - self.lastAdmireAt < 5 then
					self.callbacks.onToast("Patiente quelques secondes avant d'admirer à nouveau.", C.CTA_BOT)
					return
				end
				self.lastAdmireAt = now
				self.callbacks.onAdmireCreature(selectedCreature.id, tonumber(insp.plotIndex))
				self.callbacks.onToast("Tu admires " .. (if sp then sp.nameFr else "cette créature") .. " !", C.CTA_BOT)
			end,
		})
	else
		local noCr = Instance.new("TextLabel")
		noCr.LayoutOrder = nextOrder()
		noCr.Size = UDim2.new(1, 0, 0, 44)
		noCr.BackgroundTransparency = 1
		noCr.Font = F.BODY
		noCr.Text = "Terrain en lecture seule."
		noCr.TextColor3 = C.DISABLED_INK
		noCr.TextSize = 13
		noCr.ZIndex = 36
		noCr.Parent = self.neighborsRightScroll
	end

	-- Bouton Chez moi toujours accessible en lecture seule
	UIThemeV3.createButton(self.neighborsRightScroll, {
		name = "NeighborHomeBtn",
		text = "Chez moi",
		style = "blue",
		size = UDim2.new(1, 0, 0, 38),
		layoutOrder = nextOrder(),
		textSize = 14,
		cornerRadius = 11,
		zIndex = 36,
		useDisplayFont = false,
		onActivated = function()
			self:close()
			if self.callbacks.onReturnHome then
				self.callbacks.onReturnHome()
			end
		end,
	})
end

return InventoryDexUI
