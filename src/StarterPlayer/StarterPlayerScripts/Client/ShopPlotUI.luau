--!strict
--[[
	ShopPlotUI.luau
	Écrans V3 de gestion Boutique / Arc Conducteur / Terrain (MixAMonster V3 — Planche.png cadres 5 & 8) :
	- Voile translucide #0A294A, grand titre blanc détouré, croix corail ×, bascule discrète haut-gauche
	- Vue "eggs" (Écran 05 · Choisis un œuf) : 3 tuiles bleu ciel / jaune sélectionné avec portrait 3D
	  transparent, nom court + durée effective réelle (sans répéter le prix), pilule ivoire de taux
	  réels ou statut d'incubation, et CTA jaune unique (Acheter / Gratuit / Éclore / Voir le nid /
	  Barre pleine / Manque X). Mise à jour 100 % incrémentale en place.
	- Vue "weather" (Écran 08 · Arc conducteur) : composition héroïque Conducteur 1 — éclair brisé —
	  Œuf 3D — éclair brisé — Conducteur 2, pilule ivoire 4 états avec vrais taux Genetics,
	  et déclenchement réel de la Balise Météo (Micro-Orage, Blizzard, Boréale si Bi-Climat débloqué).
	- Vue "upgrades" (Terrain) : cartes ivoire V3 des 4 améliorations principales + section repliée
	  discrète "Technologies post-Dc" (Zone 2, Stabilisateur, Bi-Climat).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))

local PortraitReveal = require(script.Parent:WaitForChild("PortraitReveal"))
local UIThemeV3 = require(script.Parent:WaitForChild("UIThemeV3"))

local C = UIThemeV3.COLORS
local F = UIThemeV3.FONTS

local ShopPlotUI = {}
ShopPlotUI.__index = ShopPlotUI

export type ShopPlotCallbacks = {
	onBuyEgg: (eggId: string) -> (),

	onBuyUpgrade: (upgradeId: string) -> (),
	onActivateBeacon: (weatherType: string) -> (),
	onToast: (msg: string, color: Color3?) -> (),
	onClosed: () -> (),
	onModalVisibilityChanged: ((isOpen: boolean) -> ())?,
}

local EGG_SHORT_NAMES: { [string]: string } = {
	egg_meadow = "Clairière",
	egg_storm = "Orage",
	egg_abyss = "Nébuleuse",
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

local function formatMult(numStr: any, denStr: any): string
	local num = parseBig(tostring(numStr or "1"))
	local den = tonumber(denStr) or 1
	if den > 1 then
		local nNum = tonumber(BigInt.toString(num))
		if nNum then
			return string.format("x%.2g", nNum / den)
		end
	end
	return "x" .. BigInt.formatCompactFloor(num)
end

local function clearViewportHolder(holder: Instance)
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function analyzePlotConductivePair(profile: any): (boolean, boolean, number)
	local conductivePlaced: { { creature: any, pos: Vector3 } } = {}
	for _, cr in ipairs((profile and profile.creatures) or {}) do
		if cr.slotIndex ~= nil then
			local spDef = GameConfig.SPECIES[cr.speciesId]
			local pos = GameConfig.PLOT_SLOT_OFFSETS[cr.slotIndex]
			if spDef and spDef.isConductive == true and pos then
				table.insert(conductivePlaced, { creature = cr, pos = pos })
			end
		end
	end

	local count = #conductivePlaced
	if count < 2 then
		return false, false, count
	end

	local hasPairInRange = false
	local pairCoversInc = false

	for i = 1, count - 1 do
		local a = conductivePlaced[i]
		for j = i + 1, count do
			local b = conductivePlaced[j]
			local maxDist = GameConfig.ARC_MAX_DISTANCE
			if a.creature.size == "Titanic" or b.creature.size == "Titanic" then
				maxDist += GameConfig.ARC_TITANIC_BONUS
			end
			if (a.pos - b.pos).Magnitude <= maxDist then
				hasPairInRange = true
				local mid = (a.pos + b.pos) * 0.5
				for _,egg in profile.pendingEggs do
					local incPos = egg.slotIndex and GameConfig.PLOT_SLOT_OFFSETS[egg.slotIndex]
					if incPos and (mid - incPos).Magnitude <= GameConfig.ARC_EGG_RADIUS then
						pairCoversInc = true
					end
				end
			end
		end
	end

	return hasPairInRange, pairCoversInc, count
end

-- Sélectionne jusqu'à 2 créatures conductrices possédées (priorité aux créatures placées sur le terrain)
local function pickDisplayedConductors(profile: any): (string, boolean, { string }?, string?, string, boolean, { string }?, string?)
	local owned: { any } = {}
	for _, cr in ipairs((profile and profile.creatures) or {}) do
		local sp = GameConfig.SPECIES[cr.speciesId]
		if sp and sp.isConductive == true then
			table.insert(owned, cr)
		end
	end
	table.sort(owned, function(a, b)
		local pa = if a.slotIndex ~= nil then 1 else 0
		local pb = if b.slotIndex ~= nil then 1 else 0
		if pa ~= pb then
			return pa > pb
		end
		return (tonumber(a.slotIndex) or 99) < (tonumber(b.slotIndex) or 99)
	end)

	local c1 = owned[1]
	local c2 = owned[2]

	local sp1 = if c1 then tostring(c1.speciesId) else "voltine"
	local sil1 = (c1 == nil)
	local mut1 = if c1 then c1.mutations else nil
	local sz1 = if c1 then c1.size else "Normal"

	local sp2 = if c2 then tostring(c2.speciesId) else "ferroc"
	local sil2 = (c2 == nil)
	local mut2 = if c2 then c2.mutations else nil
	local sz2 = if c2 then c2.size else "Normal"

	return sp1, sil1, mut1, sz1, sp2, sil2, mut2, sz2
end

local function makeTransparentEggPortrait(holder: Instance, eggId: string, arcCharged: boolean, zIndex: number): ViewportFrame
	local vp = PortraitReveal.createEggPortrait(holder, {
		eggId = eggId,
		arcCharged = arcCharged,
		transparentBg = true,
		cornerRadius = 0,
		sizeUdim = UDim2.fromScale(1, 1),
		position = UDim2.fromScale(0, 0),
		zIndex = zIndex,
	} :: any)
	vp.BackgroundTransparency = 1
	local stroke = vp:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke:Destroy()
	end
	return vp
end

local function makeTransparentCreaturePortrait(
	holder: Instance,
	speciesId: string,
	silhouette: boolean,
	mutations: { string }?,
	sizeId: string?,
	yawDeg: number,
	zIndex: number
): ViewportFrame
	local vp = PortraitReveal.createCreaturePortrait(holder, {
		speciesId = speciesId,
		silhouette = silhouette,
		mutations = mutations,
		size = sizeId or "Normal",
		transparentBg = true,
		uniformGridScale = true,
		cornerRadius = 0,
		sizeUdim = UDim2.fromScale(1, 1),
		position = UDim2.fromScale(0, 0),
		yawDeg = yawDeg,
		zIndex = zIndex,
	} :: any)
	vp.BackgroundTransparency = 1
	local stroke = vp:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke:Destroy()
	end
	local grad = vp:FindFirstChildOfClass("UIGradient")
	if grad then
		grad:Destroy()
	end
	return vp
end

----------------------------------------------------------------------
-- Construction & Cycle de vie
----------------------------------------------------------------------

type EggTileWidget = {
	root: Frame,
	whiteRing: Frame,
	btn: TextButton,
	portraitHost: Frame,
	label: TextLabel,
	hasPortrait: boolean,
}

type UpgradeCardRefs = {
	card: Frame,
	titleLbl: TextLabel,
	descLbl: TextLabel,
	btnHandle: UIThemeV3.V3ButtonHandle,
	canBuy: boolean,
	upgradeId: string,
}

function ShopPlotUI.new(screenGui: ScreenGui, callbacks: ShopPlotCallbacks)
	local self = setmetatable({}, ShopPlotUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any

	self.activeTab = "eggs" -- "eggs" | "weather" | "upgrades"
	self.selectedEggId = "egg_meadow"
	self.postDcExpanded = false

	-- Suivi de confirmation juste après achat d'un œuf (résistant aux ticks RE_StateDelta)





	-- Action courante du bouton principal d'œufs & météo
	self.eggPrimaryAction = nil :: (() -> ())?
	self.weatherStormAction = nil :: (() -> ())?
	self.weatherBlizzardAction = nil :: (() -> ())?
	self.weatherBorealAction = nil :: (() -> ())?
	self.lastWeatherVisualSig = ""

	self:_buildShell()
	return self
end

function ShopPlotUI:_buildShell()
	-- Voile translucide plein écran #0A294A bloquant les clics 3D
	local overlay = UIThemeV3.createShadeBackdrop(self.gui, "ShopPlotOverlay", 30, nil)
	self.overlay = overlay

	-- Grand titre blanc détouré centré en haut
	local titleLbl, titleShadow = UIThemeV3.createOutlinedTitle(
		overlay,
		"Boutique",
		28,
		UDim2.new(0.5, 0, 0, 32),
		36,
		"ShopModalTitle"
	)
	self.titleLbl = titleLbl
	self.titleShadow = titleShadow

	-- Croix corail × en haut à droite
	self.closeBtn = UIThemeV3.createCloseButton(overlay, function()
		self:close()
	end, 42)

	-- Petite bascule discrète en haut (Œufs / Arc / Terrain)
	local switcher = Instance.new("Frame")
	switcher.Name = "ShopNavSwitcher"
	UIThemeV3.layoutHeader(switcher, titleLbl, titleShadow, 222)
	switcher.BackgroundTransparency = 1
	switcher.ZIndex = 42
	switcher.Parent = overlay

	local swLayout = Instance.new("UIListLayout")
	swLayout.FillDirection = Enum.FillDirection.Horizontal
	swLayout.SortOrder = Enum.SortOrder.LayoutOrder
	swLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	swLayout.Padding = UDim.new(0, 8)
	swLayout.Parent = switcher

	local navDefs = {
		{ id = "eggs", label = "Œufs", width = 62, order = 1 },
		{ id = "weather", label = "Météo", width = 66, order = 2 },
		{ id = "upgrades", label = "Terrain", width = 78, order = 3 },
	}
	self.navBtns = {} :: { [string]: UIThemeV3.V3ButtonHandle }
	for _, nd in ipairs(navDefs) do
		local handle = UIThemeV3.createButton(switcher, {
			name = "Tab_" .. nd.id,
			text = nd.label,
			style = "notice",
			size = UDim2.fromOffset(nd.width, 43),
			layoutOrder = nd.order,
			textSize = 12,
			cornerRadius = 9,
			zIndex = 43,
			useDisplayFont = false,
			onActivated = function()
				if self.activeTab ~= nd.id then
					self.activeTab = nd.id

					self:_syncActiveView()
				end
			end,
		})
		self.navBtns[nd.id] = handle
	end

	-- Scène centrale aérée (sans fenêtre rectangulaire lourde)
	local stage = Instance.new("Frame")
	stage.Name = "ShopContentStage"
	stage.AnchorPoint = Vector2.new(0.5, 0)
	stage.Position = UDim2.new(0.5, 0, 0, 58)
	stage.Size = UDim2.new(0.96, 0, 1, -66)
	stage.BackgroundTransparency = 1
	stage.ZIndex = 32
	stage.Parent = overlay

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(860, 520)
	sc.Parent = stage

	self.stage = stage

	self:_buildEggsPage()
	self:_buildWeatherPage()
	self:_buildUpgradesPage()
end

----------------------------------------------------------------------
-- VUE 1 : ÉCRAN 05 · CHOISIS UN ŒUF (fidèle à Planche.png cadre 5)
----------------------------------------------------------------------

function ShopPlotUI:_buildEggsPage()
	local page = Instance.new("Frame")
	page.Name = "PageEggs"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.ZIndex = 32
	page.Parent = self.stage

	-- Rangée des 3 tuiles d'œufs côte à côte sur la même ligne de base (~42 % hauteur écran)
	local cardsRow = Instance.new("Frame")
	cardsRow.Name = "EggCardsRow"
	cardsRow.AnchorPoint = Vector2.new(0.5, 0.5)
	cardsRow.Position = UDim2.fromScale(0.5, 0.34)
	cardsRow.Size = UDim2.new(0.92, 0, 0.56, 0)
	cardsRow.BackgroundTransparency = 1
	cardsRow.ZIndex = 33
	cardsRow.Parent = page

	local rowConstraint = Instance.new("UISizeConstraint")
	rowConstraint.MaxSize = Vector2.new(740, 262)
	rowConstraint.Parent = cardsRow

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 12)
	rowLayout.Parent = cardsRow

	self.eggTiles = {} :: { [string]: EggTileWidget }

	for idx, eggId in ipairs(GameConfig.EGG_ORDER) do
		local root = Instance.new("Frame")
		root.Name = "EggTile_" .. eggId
		root.LayoutOrder = idx
		root.Size = UDim2.new(1 / 3, -10, 0.94, 0)
		root.BackgroundTransparency = 1
		root.ZIndex = 33
		root.Parent = cardsRow

		-- Contour blanc externe (visible uniquement sur la tuile sélectionnée)
		local whiteRing = Instance.new("Frame")
		whiteRing.Name = "SelectedWhiteRing"
		whiteRing.AnchorPoint = Vector2.new(0.5, 0.5)
		whiteRing.Position = UDim2.fromScale(0.5, 0.5)
		whiteRing.Size = UDim2.new(1, 8, 1, 8)
		whiteRing.BackgroundTransparency = 1
		whiteRing.Visible = false
		whiteRing.ZIndex = 33
		whiteRing.Parent = root
		UIThemeV3.addCorner(whiteRing, 17)
		UIThemeV3.addBorderStroke(whiteRing, C.WHITE, 3.2, 0)

		-- Ombre basse solide
		UIThemeV3.addSolidShadow(root, 14, 4, C.INK, 34)

		-- Face tactile de la tuile
		local btn = Instance.new("TextButton")
		btn.Name = "EggCard_" .. eggId
		btn.Size = UDim2.fromScale(1, 1)
		btn.BackgroundColor3 = C.WHITE
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.Active = true
		btn.ZIndex = 35
		btn.Parent = root
		UIThemeV3.addCorner(btn, 14)
		UIThemeV3.addBorderStroke(btn, C.INK, 2.6, 0)

		local top = if eggId == "egg_meadow" then "A7F884" elseif eggId == "egg_storm" then "8CEFFF" else "F3ACFF"
		local bottom = if eggId == "egg_meadow" then "28BF79" elseif eggId == "egg_storm" then "3683FF" else "9D4EEF"
		UIThemeV3.addGradient(btn, Color3.fromHex(top), Color3.fromHex(bottom), 90)
		UIThemeV3.addTopShine(btn, 14, 36)

		-- Hôte du portrait 3D transparent
		local portraitHost = Instance.new("Frame")
		portraitHost.Name = "EggPortraitHost"
		portraitHost.Position = UDim2.new(0, 6, 0, 4)
		portraitHost.Size = UDim2.new(1, -12, 0.74, -2)
		portraitHost.BackgroundTransparency = 1
		portraitHost.ZIndex = 37
		portraitHost.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.Name = "EggTileLabel"
		lbl.AnchorPoint = Vector2.new(0.5, 1)
		lbl.Position = UDim2.new(0.5, 0, 1, -6)
		lbl.Size = UDim2.new(1, -10, 0, 22)
		lbl.BackgroundTransparency = 1
		lbl.Font = F.UI
		lbl.Text = (EGG_SHORT_NAMES[eggId] or eggId)
		lbl.TextColor3 = C.INK
		lbl.TextScaled = true
		lbl.TextXAlignment = Enum.TextXAlignment.Center
		lbl.ZIndex = 38
		lbl.Parent = btn
		UIThemeV3.outline(lbl, 2)

		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 11
		tc.MaxTextSize = 17
		tc.Parent = lbl

		btn.Activated:Connect(function()
			-- Sélectionne uniquement : ne débite jamais rien !
			self.selectedEggId = eggId

			self:_updateEggsInPlace()
		end)

		self.eggTiles[eggId] = {
			root = root,
			whiteRing = whiteRing,
			btn = btn,
			portraitHost = portraitHost,
			label = lbl,
			hasPortrait = false,
		}
	end

	local pool = Instance.new("Frame")
	pool.Name = "EggPool"
	pool.AnchorPoint = Vector2.new(0.5, 0.5)
	pool.Position = UDim2.fromScale(0.5, 0.70)
	pool.Size = UDim2.fromOffset(0, 38)
	pool.BackgroundTransparency = 1
	pool.AutomaticSize = Enum.AutomaticSize.X
	pool.ZIndex = 36
	pool.Parent = page
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = pool
	self.poolRow = pool

	-- Un seul gros CTA jaune en bas (~85 % hauteur écran)
	local ctaHandle = UIThemeV3.createButton(page, {
		name = "EggPrimaryActionBtn",
		text = "Acheter · 25",
		style = "cta",
		size = UDim2.fromOffset(220, 48),
		position = UDim2.fromScale(0.5, 0.88),
		anchorPoint = Vector2.new(0.5, 0.5),
		textSize = 19,
		cornerRadius = 13,
		zIndex = 36,
		onActivated = function()
			if self.eggPrimaryAction then
				self.eggPrimaryAction()
			end
		end,
	})
	self.eggCtaHandle = ctaHandle
	self.eggsPage = page
end

function ShopPlotUI:_ensureEggPortraits()
	for _, eggId in ipairs(GameConfig.EGG_ORDER) do
		local tile = self.eggTiles[eggId]
		if tile and not tile.hasPortrait then
			clearViewportHolder(tile.portraitHost)
			makeTransparentEggPortrait(tile.portraitHost, eggId, false, 37)
			tile.hasPortrait = true
		end
	end
end

function ShopPlotUI:_updateEggsInPlace()
	local profile = self.state and self.state.profile
	if not profile then
		return
	end

	self:_ensureEggPortraits()

	local balanceBi = parseBig(profile.coins)
	local pendingEggs = profile.pendingEggs or {}
	local creatures = profile.creatures or {}
	local bagFull = GameConfig.freeEggKey(pendingEggs) == nil
	local meadowCostBi = parseBig(GameConfig.EGGS.egg_meadow.cost)
	local isSafetyEligible = (#creatures == 0) and (#pendingEggs == 0) and (not BigInt.gte(balanceBi, meadowCostBi))

	-- Mise à jour en place des 3 tuiles (sans rien détruire)
	for _, eggId in ipairs(GameConfig.EGG_ORDER) do
		local tile = self.eggTiles[eggId]
		local eggDef = GameConfig.EGGS[eggId]
		if tile and eggDef then
			local isSel = self.selectedEggId == eggId
			tile.label.Text = EGG_SHORT_NAMES[eggId] or eggDef.nameFr
			tile.whiteRing.Visible = isSel
		end
	end

	-- Pilule ivoire & CTA unique
	local selEggId = self.selectedEggId
	local selDef = GameConfig.EGGS[selEggId] or GameConfig.EGGS.egg_meadow
	local selCostBi = parseBig(selDef.cost)
	local selFreeNow = (selEggId == "egg_meadow" and isSafetyEligible)
	local selCanAfford = selFreeNow or BigInt.gte(balanceBi, selCostBi)
	local seen = profile.codex.discoveredSpecies
	local signature = selEggId
	for _, entry in selDef.pool do
		if seen[entry.speciesId] then
			signature ..= entry.speciesId
		end
	end
	if self.poolEggId ~= signature then
		self.poolEggId = signature
		clearViewportHolder(self.poolRow)
		for i, entry in ipairs(selDef.pool) do
			local known = seen[entry.speciesId] ~= nil
			if known then
				local portrait = PortraitReveal.createCreaturePortrait(self.poolRow, {
					speciesId = entry.speciesId,
					transparentBg = true,
					uniformGridScale = true,
					sizeUdim = UDim2.fromOffset(36, 36),
					zIndex = 37,
				})
				portrait.LayoutOrder = i * 2
			end
			local label = Instance.new("TextLabel")
			label.LayoutOrder = i * 2 + 1
			label.BackgroundTransparency = 1
			label.AutomaticSize = Enum.AutomaticSize.X
			label.Size = UDim2.fromOffset(0, 32)
			UIThemeV3.outline(label, 2.4)
			label.TextSize = 17
			if known then
				label.Text = GameConfig.SPECIES[entry.speciesId].nameFr
					.. "  "
					.. tostring(entry.weightBps / 100)
					.. " %"
			else
				label.Text = "?"
				label.TextSize = 30
				label.Size = UDim2.fromOffset(38, 34)
				label.TextColor3 = Color3.fromHex("FFE45B")
			end
			label.ZIndex = 37
			label.Parent = self.poolRow
		end
	end
	local action = self.eggCtaHandle
	if bagFull then
		action.setStyle("disabled")
		action.setText("Barre pleine")
		self.eggPrimaryAction = nil
	elseif selCanAfford then
		action.setStyle("cta")
		if selFreeNow then
			action.setText("Gratuit")
		else
			action.setText("Acheter  " .. BigInt.formatCompactCeil(selCostBi), true)
		end
		self.eggPrimaryAction = function()
			self.callbacks.onBuyEgg(selEggId)
		end
	else
		action.setStyle("disabled")
		action.setText("Prix  " .. BigInt.formatCompactCeil(selCostBi), true)
		self.eggPrimaryAction = nil
	end
end

-- VUE 2 : ÉCRAN 08 · ARC CONDUCTEUR (fidèle à Planche.png cadre 8)
----------------------------------------------------------------------

function ShopPlotUI:_buildWeatherPage()
	local page = Instance.new("Frame")
	page.Name = "PageWeather"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.ZIndex = 32
	page.Parent = self.stage

	-- Discret bandeau d'état météo en haut de la scène
	local statusPill, statusPillLbl = UIThemeV3.createPillTag(page, {
		name = "WeatherStatusPill",
		text = "Météo : Calme · Balise prête",
		style = "notice",
		position = UDim2.fromScale(0.5, 0.05),
		textSize = 12,
		zIndex = 36,
		minWidth = 170,
	})
	statusPill.Size = UDim2.fromOffset(170, 26)
	self.weatherStatusPillLbl = statusPillLbl

	-- Composition centrale héroïque (~42 % hauteur écran)
	local hero = Instance.new("Frame")
	hero.Name = "ArcHeroStage"
	hero.AnchorPoint = Vector2.new(0.5, 0.5)
	hero.Position = UDim2.fromScale(0.5, 0.38)
	hero.Size = UDim2.new(0.94, 0, 0.52, 0)
	hero.BackgroundTransparency = 1
	hero.ZIndex = 33
	hero.Parent = page

	local heroMax = Instance.new("UISizeConstraint")
	heroMax.MaxSize = Vector2.new(640, 210)
	heroMax.Parent = hero

	for _, x in { 0.35, 0.65 } do
		local icon = UIThemeV3.createPictogram(hero, "weather_storm", 40, 35)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(x, 0.5)
	end

	-- Conducteur 1 à gauche (X = 22 %)
	local leftHost = Instance.new("Frame")
	leftHost.Name = "ConductorLeftHost"
	leftHost.AnchorPoint = Vector2.new(0.5, 0.5)
	leftHost.Position = UDim2.fromScale(0.20, 0.50)
	leftHost.Size = UDim2.fromScale(0.26, 0.88)
	leftHost.BackgroundTransparency = 1
	leftHost.ZIndex = 36
	leftHost.Parent = hero

	-- Œuf 3D au centre (X = 50 %)
	local eggHost = Instance.new("Frame")
	eggHost.Name = "ArcEggCenterHost"
	eggHost.AnchorPoint = Vector2.new(0.5, 0.5)
	eggHost.Position = UDim2.fromScale(0.50, 0.48)
	eggHost.Size = UDim2.fromScale(0.30, 0.96)
	eggHost.BackgroundTransparency = 1
	eggHost.ZIndex = 37
	eggHost.Parent = hero

	-- Conducteur 2 à droite (X = 78 %)
	local rightHost = Instance.new("Frame")
	rightHost.Name = "ConductorRightHost"
	rightHost.AnchorPoint = Vector2.new(0.5, 0.5)
	rightHost.Position = UDim2.fromScale(0.80, 0.50)
	rightHost.Size = UDim2.fromScale(0.26, 0.88)
	rightHost.BackgroundTransparency = 1
	rightHost.ZIndex = 36
	rightHost.Parent = hero

	self.arcLeftHost = leftHost
	self.arcEggHost = eggHost
	self.arcRightHost = rightHost

	local arcPill, arcPillLbl = UIThemeV3.createPillTag(page, {
		name = "ArcInfoPill",
		text = "Charge ton œuf",
		style = "notice",
		position = UDim2.fromScale(0.5, 0.70),
		textSize = 20,
		zIndex = 36,
		minWidth = 220,
	})
	self.arcInfoPill = arcPill
	self.arcInfoPillLbl = arcPillLbl

	-- Barre d'actions Balise Météo en bas (~86 % hauteur écran)
	local actionsRow = Instance.new("Frame")
	actionsRow.Name = "WeatherActionsRow"
	actionsRow.AnchorPoint = Vector2.new(0.5, 0.5)
	actionsRow.Position = UDim2.fromScale(0.5, 0.88)
	actionsRow.Size = UDim2.new(0.96, 0, 0, 52)
	actionsRow.BackgroundTransparency = 1
	actionsRow.ZIndex = 36
	actionsRow.Parent = page

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actLayout.Padding = UDim.new(0, 10)
	actLayout.Parent = actionsRow

	self.weatherStormBtn = UIThemeV3.createButton(actionsRow, {
		name = "WeatherStormBtn",
		text = "Micro-Orage · 150",
		style = "cta",
		size = UDim2.fromOffset(216, 48),
		layoutOrder = 1,
		textSize = 17,
		cornerRadius = 13,
		zIndex = 37,
		onActivated = function()
			if self.weatherStormAction then
				self.weatherStormAction()
			end
		end,
	})

	self.weatherBlizzardBtn = UIThemeV3.createButton(actionsRow, {
		name = "WeatherBlizzardBtn",
		text = "Blizzard · 200",
		style = "blue",
		size = UDim2.fromOffset(152, 44),
		layoutOrder = 2,
		textSize = 14,
		cornerRadius = 12,
		zIndex = 37,
		onActivated = function()
			if self.weatherBlizzardAction then
				self.weatherBlizzardAction()
			end
		end,
	})

	self.weatherBorealBtn = UIThemeV3.createButton(actionsRow, {
		name = "WeatherBorealBtn",
		text = "Boréale",
		style = "blue",
		size = UDim2.fromOffset(146, 44),
		layoutOrder = 3,
		textSize = 14,
		cornerRadius = 12,
		zIndex = 37,
		onActivated = function()
			if self.weatherBorealAction then
				self.weatherBorealAction()
			end
		end,
	})
	self.weatherBorealBtn.root.Visible = false

	self.weatherPage = page
end

function ShopPlotUI:_updateWeatherInPlace()
	local profile = self.state and self.state.profile
	if not profile then
		return
	end

	local balanceBi = parseBig(profile.coins)
	local nowSec = tonumber(self.state.serverTime) or os.time()
	local effW = tostring(self.state.effectiveWeather or self.state.weather or "clear")
	local locRem = math.max(0, math.floor(tonumber(self.state.localWeatherRemaining) or 0))
	local globRem = math.max(0, math.floor(tonumber(self.state.globalWeatherRemaining) or 0))
	local cdUntil = tonumber(profile.weatherBeaconCooldownUntil) or 0
	local cdRem = math.max(0, cdUntil - nowSec)

	local effDef = GameConfig.WEATHER[effW] or GameConfig.WEATHER.clear
	local remaining = if locRem > 0 then locRem else globRem
	self.weatherStatusPillLbl.Text = string.format("%s  ·  %d:%02d", effDef.nameFr, remaining // 60, remaining % 60)

	-- Analyse réelle de l'arc & de l'œuf sur socle (egg.slotIndex ~= nil)
	local _, coversIncGeom, _ = analyzePlotConductivePair(profile)
	local arcActive = self.state.myArcActive == true
	local arcInZone = (self.state.plotArcState ~= nil and self.state.plotArcState.incubatorInZone == true)

	local incubatingEgg: any = nil
	local anyEggCharged = false
	for _, egg in ipairs(profile.pendingEggs or {}) do
		if egg.slotIndex ~= nil then
			if not incubatingEgg or egg.arcChargedSnapshot then
				incubatingEgg = egg
			end
			if egg.arcChargedSnapshot == true then
				anyEggCharged = true
			end
		end
	end

	local targetEggId = if incubatingEgg then incubatingEgg.eggId else self.selectedEggId
	local effectiveArcForEgg = anyEggCharged or (arcActive and arcInZone)

	-- Portraits 3D (reconstruits uniquement si la signature visuelle change)
	local sp1, sil1, mut1, sz1, sp2, sil2, mut2, sz2 = pickDisplayedConductors(profile)
	local visSig = table.concat({
		sp1,
		tostring(sil1),
		if mut1 then table.concat(mut1, ",") else "",
		tostring(sz1),
		sp2,
		tostring(sil2),
		if mut2 then table.concat(mut2, ",") else "",
		tostring(sz2),
		tostring(targetEggId),
		tostring(effectiveArcForEgg),
	}, "|")
	if visSig ~= self.lastWeatherVisualSig then
		self.lastWeatherVisualSig = visSig
		clearViewportHolder(self.arcLeftHost)
		clearViewportHolder(self.arcEggHost)
		clearViewportHolder(self.arcRightHost)
		makeTransparentCreaturePortrait(self.arcLeftHost, sp1, sil1, mut1, sz1, 20, 36)
		makeTransparentEggPortrait(self.arcEggHost, targetEggId, effectiveArcForEgg, 37)
		makeTransparentCreaturePortrait(self.arcRightHost, sp2, sil2, mut2, sz2, -20, 36)
	end

	if effectiveArcForEgg then
		self.arcInfoPillLbl.Text = "Ton œuf est chargé !"
	elseif coversIncGeom then
		self.arcInfoPillLbl.Text = "Lance un orage pour charger ton œuf."
	elseif not incubatingEgg then
		self.arcInfoPillLbl.Text = "Pose un œuf près de 2 monstres ⚡"
	else
		self.arcInfoPillLbl.Text = "Place 2 monstres ⚡ près de ton œuf"
	end

	-- Boutons réels de la Balise Météo (jamais de contournement gratuit)
	local function configureBeaconButton(
		handle: UIThemeV3.V3ButtonHandle,
		weatherId: string,
		labelPrefix: string,
		activeStyle: string,
		unlocked: boolean
	): (() -> ())?
		local cfg = GameConfig.UPGRADES.weatherBeacon.triggers[weatherId]
		if not cfg or not unlocked then
			handle.setStyle("disabled")
			handle.setEnabled(false)
			handle.setText(labelPrefix)
			return nil
		end

		local costBi = parseBig(cfg.cost)
		local canAfford = BigInt.gte(balanceBi, costBi)
		if cdRem > 0 then
			handle.setStyle("disabled")
			handle.setEnabled(false)
			handle.setText(string.format("%s · %d:%02d", labelPrefix, cdRem // 60, cdRem % 60))
			return nil
		elseif canAfford then
			handle.setStyle(activeStyle)
			handle.setEnabled(true)
			handle.setText(labelPrefix .. " · " .. BigInt.formatCompactCeil(costBi), true)
			return function()
				self.callbacks.onActivateBeacon(weatherId)
			end
		else
			handle.setStyle("disabled")
			handle.setEnabled(false)
			handle.setText(labelPrefix .. " · " .. BigInt.formatCompactCeil(costBi), true)
			return nil
		end
	end

	self.weatherStormAction = configureBeaconButton(self.weatherStormBtn, "storm", "Orage", "gold", true)
	self.weatherBlizzardAction = configureBeaconButton(self.weatherBlizzardBtn, "blizzard", "Blizzard", "blue", true)

	local dualClimateOwned = profile.upgrades ~= nil and profile.upgrades.dualClimateIncubator == true
	self.weatherBorealBtn.root.Visible = dualClimateOwned
	if dualClimateOwned then
		self.weatherBorealAction = configureBeaconButton(self.weatherBorealBtn, "boreal", "Boréale", "blue", true)
	else
		self.weatherBorealAction = nil
	end
end

----------------------------------------------------------------------
-- VUE 3 : TERRAIN (Améliorations V3 ivoire + Technologies post-Dc)
----------------------------------------------------------------------

function ShopPlotUI:_createUpgradeCard(parent: Instance, order: number, upgradeId: string): UpgradeCardRefs
	local card = Instance.new("Frame")
	card.Name = "Upg_" .. upgradeId
	card.LayoutOrder = order
	card.Size = UDim2.new(1, 0, 0, 66)
	card.BackgroundColor3 = C.IVORY_BOX
	card.BorderSizePixel = 0
	card.ZIndex = 34
	card.Parent = parent
	UIThemeV3.addCorner(card, 13)
	UIThemeV3.addBorderStroke(card, C.INK, 2.4, 0)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = card

	local icon = UIThemeV3.createPictogram(
		card,
		if upgradeId == "plotSlots"
			then "home"
			elseif upgradeId == "incubatorLevel" then "egg"
			elseif upgradeId == "lineageAmpLevel" then "codex"
			else "coin",
		32,
		36
	)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.fromScale(0, 0.5)
	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0.62, -48, 1, 0)
	leftCol.Position = UDim2.fromOffset(42, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.ZIndex = 35
	leftCol.Parent = card

	local lL = Instance.new("UIListLayout")
	lL.FillDirection = Enum.FillDirection.Vertical
	lL.SortOrder = Enum.SortOrder.LayoutOrder
	lL.VerticalAlignment = Enum.VerticalAlignment.Center
	lL.Padding = UDim.new(0, 2)
	lL.Parent = leftCol

	local titleLbl = Instance.new("TextLabel")
	titleLbl.LayoutOrder = 1
	titleLbl.Size = UDim2.new(1, 0, 0, 22)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = F.DISPLAY
	titleLbl.Text = upgradeId
	titleLbl.TextColor3 = C.INK
	titleLbl.TextSize = 17
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 36
	titleLbl.Parent = leftCol

	local descLbl = Instance.new("TextLabel")
	descLbl.LayoutOrder = 2
	descLbl.Size = UDim2.new(1, 0, 0, 24)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = F.BODY
	descLbl.Text = ""
	descLbl.TextColor3 = C.DISABLED_INK
	descLbl.TextSize = 12
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.ZIndex = 36
	descLbl.Parent = leftCol

	local refs: UpgradeCardRefs = {
		card = card,
		titleLbl = titleLbl,
		descLbl = descLbl,
		btnHandle = nil :: any,
		canBuy = false,
		upgradeId = upgradeId,
	}

	local btnHandle = UIThemeV3.createButton(card, {
		name = "Buy_" .. upgradeId,
		text = "—",
		style = "disabled",
		size = UDim2.new(0.38, 0, 0, 44),
		position = UDim2.new(1, 0, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		textSize = 14,
		cornerRadius = 11,
		zIndex = 36,
		useDisplayFont = false,
		onActivated = function()
			if refs.canBuy then
				self.callbacks.onBuyUpgrade(refs.upgradeId)
			end
		end,
	})
	refs.btnHandle = btnHandle

	return refs
end

function ShopPlotUI:_buildUpgradesPage()
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "PageUpgrades"
	scroll.AnchorPoint = Vector2.new(0.5, 0)
	scroll.Position = UDim2.fromScale(0.5, 0)
	scroll.Size = UDim2.new(0.92, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = C.IVORY
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Visible = false
	scroll.ZIndex = 32
	scroll.Parent = self.stage

	local maxC = Instance.new("UISizeConstraint")
	maxC.MaxSize = Vector2.new(660, 520)
	maxC.Parent = scroll

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 16)
	pad.Parent = scroll

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 9)
	layout.Parent = scroll

	-- 4 améliorations principales
	self.upgCards = {
		plotSlots = self:_createUpgradeCard(scroll, 1, "plotSlots"),
		incubatorLevel = self:_createUpgradeCard(scroll, 2, "incubatorLevel"),
		lineageAmpLevel = self:_createUpgradeCard(scroll, 3, "lineageAmpLevel"),
		resonanceLevel = self:_createUpgradeCard(scroll, 4, "resonanceLevel"),
	} :: { [string]: UpgradeCardRefs }

	-- Bouton dépliable discret : Technologies post-Dc
	self.postDcToggle = UIThemeV3.createButton(scroll, {
		name = "PostDcToggle",
		text = "Technologies post-Dc ›",
		style = "notice",
		size = UDim2.new(1, 0, 0, 38),
		layoutOrder = 5,
		textSize = 13,
		cornerRadius = 11,
		zIndex = 34,
		useDisplayFont = false,
		onActivated = function()
			self.postDcExpanded = not self.postDcExpanded
			self:_updateUpgradesInPlace()
		end,
	})

	local postContainer = Instance.new("Frame")
	postContainer.Name = "PostDcContainer"
	postContainer.LayoutOrder = 6
	postContainer.Size = UDim2.new(1, 0, 0, 0)
	postContainer.AutomaticSize = Enum.AutomaticSize.Y
	postContainer.BackgroundTransparency = 1
	postContainer.Visible = false
	postContainer.ZIndex = 33
	postContainer.Parent = scroll

	local pcL = Instance.new("UIListLayout")
	pcL.FillDirection = Enum.FillDirection.Vertical
	pcL.SortOrder = Enum.SortOrder.LayoutOrder
	pcL.Padding = UDim.new(0, 9)
	pcL.Parent = postContainer

	self.upgCards.dualMutationZone = self:_createUpgradeCard(postContainer, 1, "dualMutationZone")
	self.upgCards.traitStabilizer = self:_createUpgradeCard(postContainer, 2, "traitStabilizer")
	self.upgCards.dualClimateIncubator = self:_createUpgradeCard(postContainer, 3, "dualClimateIncubator")

	self.upgradesPage = scroll
	self.postDcContainer = postContainer
end

function ShopPlotUI:_applyUpgradeCardState(
	refs: UpgradeCardRefs,
	balanceBi: any,
	opts: {
		title: string,
		desc: string,
		costStr: string?,
		ownedOrMax: boolean,
		ownedLabel: string?,
		upgradeId: string,
	}
)
	refs.upgradeId = opts.upgradeId
	refs.titleLbl.Text = opts.title
	refs.descLbl.Text = opts.desc

	if opts.ownedOrMax then
		refs.canBuy = false
		refs.btnHandle.setStyle("blue")
		refs.btnHandle.setEnabled(true)
		refs.btnHandle.setText(opts.ownedLabel or "Niveau max ✓")
		return
	end

	local costBi = parseBig(opts.costStr or "0")
	local canAfford = BigInt.gte(balanceBi, costBi)
	refs.canBuy = canAfford
	if canAfford then
		refs.btnHandle.setStyle("cta")
		refs.btnHandle.setEnabled(true)
		refs.btnHandle.setText("Améliorer · " .. BigInt.formatCompactCeil(costBi), true)
	else
		local diff = BigInt.sub(costBi, balanceBi)
		refs.btnHandle.setStyle("disabled")
		refs.btnHandle.setEnabled(false)
		refs.btnHandle.setText("Manque " .. BigInt.formatCompactCeil(diff), true)
	end
end

function ShopPlotUI:_updateUpgradesInPlace()
	local profile = self.state and self.state.profile
	if not profile then
		return
	end
	local balanceBi = parseBig(profile.coins)
	local up = profile.upgrades or {}
	local nextCosts = self.state.nextUpgradeCosts or {}

	-- 1. Emplacements (4 -> 12)
	local curSlots = tonumber(up.plotSlots) or 4
	local slotCost: string? = nextCosts.plotSlots
	if not slotCost and curSlots < GameConfig.MAX_PLOT_SLOTS then
		for _, r in ipairs(GameConfig.UPGRADES.plotSlots) do
			if r.slotCount == curSlots + 1 then
				slotCost = r.cost
				break
			end
		end
	end
	self:_applyUpgradeCardState(self.upgCards.plotSlots, balanceBi, {
		title = string.format("Socles  %d/%d", curSlots, GameConfig.MAX_PLOT_SLOTS),
		desc = string.format("Socle %d  ·  +1 monstre", math.min(curSlots + 1, GameConfig.MAX_PLOT_SLOTS)),
		costStr = slotCost,
		ownedOrMax = curSlots >= GameConfig.MAX_PLOT_SLOTS,
		upgradeId = "plotSlots",
	})

	-- 2. Éclosion (1 -> 15)
	local curInc = tonumber(up.incubatorLevel) or 1
	local curIncRow = GameConfig.UPGRADES.incubatorLevel[curInc]
	local nextIncRow = GameConfig.UPGRADES.incubatorLevel[curInc + 1]
	local incCost = nextCosts.incubatorLevel or (nextIncRow and nextIncRow.cost)
	self:_applyUpgradeCardState(self.upgCards.incubatorLevel, balanceBi, {
		title = string.format("Éclosion (%d/%d)", curInc, #GameConfig.UPGRADES.incubatorLevel),
		desc = if nextIncRow
			then string.format(
				"Vitesse +%d → +%d %%   ·   Mutations +%.1f %%",
				curIncRow and curIncRow.speedBonusPct or 0,
				nextIncRow.speedBonusPct,
				nextIncRow.commonMutBonusBps / 100
			)
			else string.format("Vitesse +%d %% · Bonus mutations au maximum.", curIncRow and curIncRow.speedBonusPct or 300),
		costStr = incCost,
		ownedOrMax = nextIncRow == nil,
		upgradeId = "incubatorLevel",
	})

	-- 3. Amplificateur de lignée (0 -> 20)
	local curLa = tonumber(up.lineageAmpLevel) or 0
	local curLaRow = GameConfig.UPGRADES.lineageAmpLevel[curLa]
	local nextLaRow = GameConfig.UPGRADES.lineageAmpLevel[curLa + 1]
	local laCost = nextCosts.lineageAmpLevel or (nextLaRow and nextLaRow.cost)
	self:_applyUpgradeCardState(self.upgCards.lineageAmpLevel, balanceBi, {
		title = string.format("Amplificateur (%d/20)", curLa),
		desc = string.format(
			"Bonus du carnet  %s%s",
			if curLaRow then formatMult(curLaRow.baseMultNum, curLaRow.baseMultDen) else "x1",
			if nextLaRow then (" → " .. formatMult(nextLaRow.baseMultNum, nextLaRow.baseMultDen)) else ""
		),
		costStr = laCost,
		ownedOrMax = nextLaRow == nil,
		upgradeId = "lineageAmpLevel",
	})

	-- 4. Résonance de terrain (0 -> 50)
	local curRes = tonumber(up.resonanceLevel) or 0
	local curResRow = GameConfig.UPGRADES.resonanceLevel[curRes]
	local nextResRow = GameConfig.UPGRADES.resonanceLevel[curRes + 1]
	local resCost = nextCosts.resonanceLevel or (nextResRow and nextResRow.cost)
	self:_applyUpgradeCardState(self.upgCards.resonanceLevel, balanceBi, {
		title = string.format("Résonance (%d/50)", curRes),
		desc = string.format(
			"Gains du terrain  %s%s",
			if curResRow then formatMult(curResRow.multNum, curResRow.multDen) else "x1",
			if nextResRow then (" → " .. formatMult(nextResRow.multNum, nextResRow.multDen)) else ""
		),
		costStr = resCost,
		ownedOrMax = nextResRow == nil,
		upgradeId = "resonanceLevel",
	})

	-- Section Technologies post-Dc repliable
	self.postDcToggle.setText(if self.postDcExpanded then "Technologies post-Dc ▾" else "Technologies post-Dc ›")
	self.postDcContainer.Visible = self.postDcExpanded

	if self.postDcExpanded then
		local dmz = GameConfig.UPGRADES.dualMutationZone
		self:_applyUpgradeCardState(self.upgCards.dualMutationZone, balanceBi, {
			title = dmz.nameFr .. " (1 Dc)",
			desc = "Socle 2 · +2,5 % Galaxie et +1,5 % Néant. Résonance ×10 à ×60.",
			costStr = dmz.unlockCost,
			ownedOrMax = up.dualMutationZone == true,
			ownedLabel = "Zone 2 active ✓",
			upgradeId = "dualMutationZone",
		})

		local ts = GameConfig.UPGRADES.traitStabilizer
		if up.traitStabilizer ~= true then
			self:_applyUpgradeCardState(self.upgCards.traitStabilizer, balanceBi, {
				title = ts.nameFr .. " (100 Dc)",
				desc = "Verrouille à 100 % un trait au Labo et accorde x25 aux lignées stabilisées.",
				costStr = ts.unlockCost,
				ownedOrMax = false,
				upgradeId = "traitStabilizer",
			})
		else
			local curTier = math.max(1, tonumber(up.stabilizerTier) or 1)
			local curTRow = ts.tiers[curTier]
			local nextTRow = ts.tiers[curTier + 1]
			self:_applyUpgradeCardState(self.upgCards.traitStabilizer, balanceBi, {
				title = string.format("Stabilisateur · Palier %d/%d", curTier, #ts.tiers),
				desc = string.format(
					"Lignée : %s%s · Frais : %d s de revenu.",
					if curTRow then formatMult(curTRow.lineageMultNum, curTRow.lineageMultDen) else "x25",
					if nextTRow then (" → " .. formatMult(nextTRow.lineageMultNum, nextTRow.lineageMultDen)) else "",
					if curTRow then curTRow.fusionFeeSecondsOfIncome else 30
				),
				costStr = nextCosts.stabilizerTier or (nextTRow and nextTRow.cost),
				ownedOrMax = nextTRow == nil,
				ownedLabel = "Palier max ✓",
				upgradeId = "stabilizerTier",
			})
		end

		local dci = GameConfig.UPGRADES.dualClimateIncubator
		self:_applyUpgradeCardState(self.upgCards.dualClimateIncubator, balanceBi, {
			title = dci.nameFr .. " (1 Td)",
			desc = "Débloque Tempête Boréale (Orage + Blizzard + Néant 5 %) et booste l'Arc (x3 / x5).",
			costStr = dci.unlockCost,
			ownedOrMax = up.dualClimateIncubator == true,
			ownedLabel = "Bi-Climat actif ✓",
			upgradeId = "dualClimateIncubator",
		})
	end
end

----------------------------------------------------------------------
-- API PUBLIQUE & LIBÉRATION DES VIEWPORTS
----------------------------------------------------------------------

function ShopPlotUI:_releaseViewports()
	self.poolEggId = nil
	clearViewportHolder(self.poolRow)
	for _, eggId in ipairs(GameConfig.EGG_ORDER) do
		local tile = self.eggTiles[eggId]
		if tile and tile.hasPortrait then
			clearViewportHolder(tile.portraitHost)
			tile.hasPortrait = false
		end
	end
	clearViewportHolder(self.arcLeftHost)
	clearViewportHolder(self.arcEggHost)
	clearViewportHolder(self.arcRightHost)
	self.lastWeatherVisualSig = ""
end

function ShopPlotUI:_syncActiveView()
	for id, handle in pairs(self.navBtns) do
		local active = (id == self.activeTab)
		handle.setStyle(if active then "gold" else "notice")
	end

	local titleText = if self.activeTab == "weather"
		then "Météo"
		elseif self.activeTab == "upgrades" then "Terrain"
		else "Boutique"
	UIThemeV3.setOutlinedTitleText(self.titleLbl, self.titleShadow, titleText)

	self.eggsPage.Visible = (self.activeTab == "eggs")
	self.weatherPage.Visible = (self.activeTab == "weather")
	self.upgradesPage.Visible = (self.activeTab == "upgrades")

	if not self.state or not self.state.profile then
		return
	end
	if self.activeTab == "eggs" then
		self:_updateEggsInPlace()
	elseif self.activeTab == "weather" then
		self:_updateWeatherInPlace()
	else
		self:_updateUpgradesInPlace()
	end
end

function ShopPlotUI:isOpen(): boolean
	return self.overlay.Visible
end

function ShopPlotUI:open(state: { [string]: any }, tabName: string?, context: { [string]: any }?)
	local wasOpen = self.overlay.Visible
	self.state = state



	if tabName == "eggs" or tabName == "upgrades" or tabName == "weather" then
		self.activeTab = tabName
	elseif tabName ~= nil then
		self.activeTab = "eggs"
	end

	if type(context) == "table" then
		if type(context.selectEggId) == "string" and GameConfig.EGGS[context.selectEggId] then
			self.selectedEggId = context.selectEggId
		end
		if context.expandPostDc == true then
			self.postDcExpanded = true
		end
	end

	self.overlay.Visible = true
	if not wasOpen and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(true)
	end
	self:_syncActiveView()
end

function ShopPlotUI:close()
	if not self.overlay.Visible then
		return
	end
	self.overlay.Visible = false

	self:_releaseViewports()
	if self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(false)
	end
	self.callbacks.onClosed()
end

function ShopPlotUI:updateState(state: { [string]: any }, _forceRebuild: boolean?)
	self.state = state
	if not self.overlay.Visible or not state or not state.profile then
		return
	end
	-- Mise à jour 100 % incrémentale en place : préserve selectedEggId, CanvasPosition et viewports
	if self.activeTab == "eggs" then
		self:_updateEggsInPlace()
	elseif self.activeTab == "weather" then
		self:_updateWeatherInPlace()
	elseif self.activeTab == "upgrades" then
		self:_updateUpgradesInPlace()
	end
end

return ShopPlotUI
