--!strict
--[[
	InventoryDexUI.luau
	Fenêtre à 3 onglets :
	- Inventaire : tri (Revenu / Espèce / Génération / Mutations), filtre par mutation,
	  Favori/Verrouiller, Placer/Retirer et sélecteur rapide d'emplacement (rapprocher 2 conducteurs).
	- Carnet (Encyclopédie) : 12 espèces (silhouettes inconnues + fiches complètes), 6 recettes & pistes,
	  et journal des lignées (lineageLog) conservé après consommation des parents.
	- Voisins : liste des autres joueurs, Visiter (téléportation devant terrain),
	  et Inspecter les lignées (lecture seule via RF_InspectNeighborPlot + bouton Admirer ✨ local).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Genetics = require(SharedFolder:WaitForChild("Genetics"))

local LocalPlayer = Players.LocalPlayer

local InventoryDexUI = {}
InventoryDexUI.__index = InventoryDexUI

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

local function clearContent(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") and not child:IsA("UIPadding") and not child:IsA("UICorner") and not child:IsA("UIStroke") then
			child:Destroy()
		end
	end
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

function InventoryDexUI.new(screenGui: ScreenGui, callbacks: {
	onToggleLock: (creatureId: string) -> (),
	onPlaceCreature: (creatureId: string, slotIndex: number?) -> (),
	onMoveCreatureSlot: (creatureId: string, targetSlot: number) -> (),
	onInspectNeighbor: (targetUserId: number) -> { [string]: any }?,
	onVisitPlot: (plotIndex: number, targetUserId: number?) -> (),
	onAdmireCreature: (creatureId: string?, plotIndex: number?) -> (),
	onToast: (msg: string, color: Color3?) -> (),
	onClosed: () -> (),
})
	local self = setmetatable({}, InventoryDexUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any
	self.activeTab = "inventory"
	self.sortMode = "income" -- "income" | "species" | "generation" | "mutations"
	self.filterMutation = "ALL" -- "ALL" | "Golden" | "Frozen" | "Electric" | "Galaxy" | "Void"
	self.slotPickerCreatureId = nil :: string?
	self.inspectedNeighborData = nil :: any
	self.lastAdmireAt = 0

	self:_buildWindow()
	return self
end

function InventoryDexUI:_buildWindow()
	local overlay = Instance.new("Frame")
	overlay.Name = "InventoryDexOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.45
	overlay.Visible = false
	overlay.ZIndex = 20
	overlay.Parent = self.gui

	local win = Instance.new("Frame")
	win.Name = "InventoryDexWindow"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.94, 0, 0.86, 0)
	win.BackgroundColor3 = hex("#141B2D")
	win.BorderSizePixel = 0
	win.ZIndex = 21
	win.Parent = overlay
	addCorner(win, 14)
	addStroke(win, hex("#A66BFF"), 2, 0.2)

	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(300, 290)
	sc.MaxSize = Vector2.new(880, 620)
	sc.Parent = win

	-- Header + Tabs
	local header = Instance.new("Frame")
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
	title.Text = "🎒 Inventaire, Carnet & Voisins"
	title.TextColor3 = hex("#F8FAFC")
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 23
	title.Parent = header
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 13
	tc.MaxTextSize = 19
	tc.Parent = title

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

	-- Barre d'onglets
	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.new(0, 10, 0, 54)
	tabBar.Size = UDim2.new(1, -20, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 22
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	local tabs = {
		{ id = "inventory", label = "🎒 Inventaire" },
		{ id = "codex", label = "📖 Carnet" },
		{ id = "neighbors", label = "🏡 Voisins" },
	}
	self.tabButtons = {} :: { [string]: TextButton }
	for _, t in ipairs(tabs) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1 / 3, -4, 1, 0)
		btn.BackgroundColor3 = hex("#1E293B")
		btn.Font = Enum.Font.GothamBold
		btn.Text = t.label
		btn.TextColor3 = hex("#E2E8F0")
		btn.TextScaled = true
		btn.ZIndex = 23
		btn.Parent = tabBar
		addCorner(btn, 8)
		local c = Instance.new("UITextSizeConstraint")
		c.MinTextSize = 11
		c.MaxTextSize = 15
		c.Parent = btn

		btn.MouseButton1Click:Connect(function()
			self.activeTab = t.id
			self.slotPickerCreatureId = nil
			self:_refresh()
		end)
		self.tabButtons[t.id] = btn
	end

	-- Zone de contenu scrollable
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.Position = UDim2.new(0, 0, 0, 98)
	scroll.Size = UDim2.new(1, 0, 1, -102)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = hex("#A66BFF")
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ZIndex = 22
	scroll.Parent = win

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 16)
	pad.Parent = scroll

	local listL = Instance.new("UIListLayout")
	listL.FillDirection = Enum.FillDirection.Vertical
	listL.SortOrder = Enum.SortOrder.LayoutOrder
	listL.Padding = UDim.new(0, 8)
	listL.Parent = scroll

	self.overlay = overlay
	self.scroll = scroll
end

function InventoryDexUI:isOpen(): boolean
	return self.overlay.Visible
end

function InventoryDexUI:open(state: { [string]: any }, tabName: string?)
	self.state = state
	if tabName then
		self.activeTab = tabName
	end
	self.overlay.Visible = true
	self:_refresh()
end

function InventoryDexUI:openNeighborInspection(state: { [string]: any }, targetUserId: number)
	self.state = state
	self.activeTab = "neighbors"
	self.overlay.Visible = true
	self:_loadNeighborInspection(targetUserId)
end

function InventoryDexUI:close()
	self.overlay.Visible = false
	self.slotPickerCreatureId = nil
	self.callbacks.onClosed()
end

function InventoryDexUI:updateState(state: { [string]: any })
	self.state = state
	if self.overlay.Visible then
		self:_refresh()
	end
end

function InventoryDexUI:_loadNeighborInspection(targetUserId: number)
	self.inspectedNeighborData = { loading = true, userId = targetUserId }
	self:_refresh()
	task.spawn(function()
		local resp = self.callbacks.onInspectNeighbor(targetUserId)
		if resp and resp.ok and resp.data then
			self.inspectedNeighborData = resp.data
		else
			self.inspectedNeighborData = { errorMsg = "Impossible d'inspecter ce terrain pour le moment." }
		end
		if self.overlay.Visible and self.activeTab == "neighbors" then
			self:_refresh()
		end
	end)
end

function InventoryDexUI:_refresh()
	for id, btn in pairs(self.tabButtons) do
		local active = (id == self.activeTab)
		btn.BackgroundColor3 = if active then hex("#7C3AED") else hex("#1E293B")
		btn.TextColor3 = if active then Color3.new(1, 1, 1) else hex("#CBD5E1")
	end

	clearContent(self.scroll)
	if not self.state or not self.state.profile then
		return
	end

	if self.activeTab == "inventory" then
		self:_renderInventory()
	elseif self.activeTab == "codex" then
		self:_renderCodex()
	else
		self:_renderNeighbors()
	end
end

----------------------------------------------------------------------
-- ONGLET 1 : INVENTAIRE (Tri, Filtre mutation, Favori, Placer/Déplacer)
----------------------------------------------------------------------

function InventoryDexUI:_renderInventory()
	local profile = self.state.profile
	local creatures = profile.creatures or {}
	local maxSlots = (profile.upgrades and profile.upgrades.plotSlots) or 4
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Barre de tri
	local sortRow = Instance.new("Frame")
	sortRow.Size = UDim2.new(1, 0, 0, 32)
	sortRow.BackgroundTransparency = 1
	sortRow.LayoutOrder = nextOrder()
	sortRow.ZIndex = 23
	sortRow.Parent = self.scroll
	local sL = Instance.new("UIListLayout")
	sL.FillDirection = Enum.FillDirection.Horizontal
	sL.Padding = UDim.new(0, 5)
	sL.Parent = sortRow

	local sortOpts = {
		{ id = "income", label = "Tri : Revenu" },
		{ id = "species", label = "Espèce" },
		{ id = "generation", label = "Génération" },
		{ id = "mutations", label = "Mutations" },
	}
	for _, opt in ipairs(sortOpts) do
		local active = (self.sortMode == opt.id)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.25, -4, 1, 0)
		btn.BackgroundColor3 = if active then hex("#0EA5E9") else hex("#1E293B")
		btn.Font = Enum.Font.GothamBold
		btn.Text = opt.label
		btn.TextColor3 = if active then Color3.new(1, 1, 1) else hex("#CBD5E1")
		btn.TextScaled = true
		btn.ZIndex = 24
		btn.Parent = sortRow
		addCorner(btn, 7)
		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 9
		tc.MaxTextSize = 12
		tc.Parent = btn
		btn.MouseButton1Click:Connect(function()
			self.sortMode = opt.id
			self:_refresh()
		end)
	end

	-- Barre de filtre par mutation (icône + texte + couleur)
	local filterRow = Instance.new("Frame")
	filterRow.Size = UDim2.new(1, 0, 0, 32)
	filterRow.BackgroundTransparency = 1
	filterRow.LayoutOrder = nextOrder()
	filterRow.ZIndex = 23
	filterRow.Parent = self.scroll
	local fL = Instance.new("UIListLayout")
	fL.FillDirection = Enum.FillDirection.Horizontal
	fL.Padding = UDim.new(0, 4)
	fL.Parent = filterRow

	local filterOpts: { { id: string, label: string, color: Color3 } } = {
		{ id = "ALL", label = "Toutes", color = hex("#64748B") },
	}
	for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
		local mDef = GameConfig.MUTATIONS[mId]
		table.insert(filterOpts, {
			id = mId,
			label = mDef.icon .. " " .. mDef.nameFr,
			color = hex(mDef.colorHex),
		})
	end

	for _, fOpt in ipairs(filterOpts) do
		local active = (self.filterMutation == fOpt.id)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1 / #filterOpts, -3, 1, 0)
		btn.BackgroundColor3 = if active then fOpt.color else hex("#1E293B")
		btn.Font = Enum.Font.GothamBold
		btn.Text = fOpt.label
		btn.TextColor3 = if active and fOpt.id ~= "Void" and fOpt.id ~= "ALL" then hex("#141B2D") else hex("#F8FAFC")
		btn.TextScaled = true
		btn.ZIndex = 24
		btn.Parent = filterRow
		addCorner(btn, 7)
		addStroke(btn, fOpt.color, 1, 0.35)
		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 8
		tc.MaxTextSize = 11
		tc.Parent = btn
		btn.MouseButton1Click:Connect(function()
			self.filterMutation = fOpt.id
			self:_refresh()
		end)
	end

	-- Carte de statut des emplacements occupés
	local slotOwnerMap: { [number]: { [string]: any } } = {}
	local placedCount = 0
	for _, c in ipairs(creatures) do
		if c.slotIndex ~= nil then
			slotOwnerMap[c.slotIndex] = c
			placedCount += 1
		end
	end

	local statsLbl = Instance.new("TextLabel")
	statsLbl.Size = UDim2.new(1, 0, 0, 22)
	statsLbl.BackgroundTransparency = 1
	statsLbl.Font = Enum.Font.GothamSemibold
	statsLbl.Text = string.format(
		"Terrain : %d / %d emplacements occupés  •  Total possédé : %d créatures  •  Astuce : rapprochez 2 conducteurs ⚡ sur Slots 1-4 !",
		placedCount,
		maxSlots,
		#creatures
	)
	statsLbl.TextColor3 = hex("#94A3B8")
	statsLbl.TextScaled = true
	statsLbl.TextXAlignment = Enum.TextXAlignment.Left
	statsLbl.LayoutOrder = nextOrder()
	statsLbl.ZIndex = 23
	statsLbl.Parent = self.scroll
	local stc = Instance.new("UITextSizeConstraint")
	stc.MinTextSize = 9
	stc.MaxTextSize = 12
	stc.Parent = statsLbl

	-- Filtrage + tri
	local filtered = {}
	local incCtx = {
		plotArcActive = self.state.myArcActive == true,
		effectiveWeather = tostring(self.state.effectiveWeather or self.state.weather or "clear"),
	}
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

	if #filtered == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 48)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.Text = "Aucune créature ne correspond à ce filtre."
		empty.TextColor3 = hex("#94A3B8")
		empty.TextSize = 14
		empty.LayoutOrder = nextOrder()
		empty.ZIndex = 23
		empty.Parent = self.scroll
		return
	end

	-- Cartes de créatures
	for _, item in ipairs(filtered) do
		local c = item.creature
		local spDef = GameConfig.SPECIES[c.speciesId]
		local szDef = GameConfig.SIZES[c.size or "Normal"]
		local isPlaced = c.slotIndex ~= nil
		local isLocked = c.locked == true
		local isCond = spDef and spDef.isConductive == true

		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = hex("#1E293B")
		card.LayoutOrder = nextOrder()
		card.ZIndex = 23
		card.Parent = self.scroll
		addCorner(card, 10)
		addStroke(card, if isPlaced then hex("#4FBF67") else hex("#334155"), 1.4, 0.25)

		local cPad = Instance.new("UIPadding")
		cPad.PaddingLeft = UDim.new(0, 10)
		cPad.PaddingRight = UDim.new(0, 10)
		cPad.PaddingTop = UDim.new(0, 8)
		cPad.PaddingBottom = UDim.new(0, 8)
		cPad.Parent = card

		local cL = Instance.new("UIListLayout")
		cL.FillDirection = Enum.FillDirection.Vertical
		cL.Padding = UDim.new(0, 6)
		cL.Parent = card

		-- Ligne titre : Nom FR + Conducteur + Taille + Génération + Revenu/s
		local topLine = Instance.new("TextLabel")
		topLine.Size = UDim2.new(1, 0, 0, 22)
		topLine.BackgroundTransparency = 1
		topLine.Font = Enum.Font.GothamBold
		topLine.Text = string.format(
			"%s%s%s • G%d • %s • +%s/s",
			if isLocked then "🔒 " else "",
			if spDef then spDef.nameFr else tostring(c.speciesId),
			if isCond then " ⚡ Conducteur" else "",
			tonumber(c.generation) or 1,
			if szDef then szDef.nameFr else "Normale",
			BigInt.formatCompactFloor(item.income)
		)
		topLine.TextColor3 = hex("#F8FAFC")
		topLine.TextScaled = true
		topLine.TextXAlignment = Enum.TextXAlignment.Left
		topLine.ZIndex = 24
		topLine.Parent = card
		local ttc = Instance.new("UITextSizeConstraint")
		ttc.MinTextSize = 11
		ttc.MaxTextSize = 15
		ttc.Parent = topLine

		-- Badges mutations (icône + texte + couleur) + emplacement + lignée
		local mutParts = {}
		for _, mId in ipairs(c.mutations or {}) do
			local mDef = GameConfig.MUTATIONS[mId]
			if mDef then
				table.insert(mutParts, mDef.icon .. " " .. mDef.nameFr)
			end
		end
		local lineageStr = ""
		if c.parentSpecies and #c.parentSpecies == 2 then
			local pA = GameConfig.SPECIES[c.parentSpecies[1]]
			local pB = GameConfig.SPECIES[c.parentSpecies[2]]
			lineageStr = string.format("  •  Lignée : %s × %s", if pA then pA.nameFr else c.parentSpecies[1], if pB then pB.nameFr else c.parentSpecies[2])
		end

		local metaLbl = Instance.new("TextLabel")
		metaLbl.Size = UDim2.new(1, 0, 0, 0)
		metaLbl.AutomaticSize = Enum.AutomaticSize.Y
		metaLbl.BackgroundTransparency = 1
		metaLbl.Font = Enum.Font.GothamMedium
		metaLbl.Text = (if isPlaced then ("📍 Emplacement #" .. tostring(c.slotIndex)) else "🎒 En inventaire")
			.. "  •  "
			.. (if #mutParts > 0 then table.concat(mutParts, "  ") else "Aucune mutation")
			.. lineageStr
		metaLbl.TextColor3 = hex("#CBD5E1")
		metaLbl.TextSize = 12
		metaLbl.TextWrapped = true
		metaLbl.TextXAlignment = Enum.TextXAlignment.Left
		metaLbl.ZIndex = 24
		metaLbl.Parent = card

		-- Boutons d'actions
		local btnRow = Instance.new("Frame")
		btnRow.Size = UDim2.new(1, 0, 0, 34)
		btnRow.BackgroundTransparency = 1
		btnRow.ZIndex = 24
		btnRow.Parent = card
		local bL = Instance.new("UIListLayout")
		bL.FillDirection = Enum.FillDirection.Horizontal
		bL.Padding = UDim.new(0, 6)
		bL.Parent = btnRow

		local lockBtn = Instance.new("TextButton")
		lockBtn.Size = UDim2.new(0.32, -4, 1, 0)
		lockBtn.BackgroundColor3 = if isLocked then hex("#F59E0B") else hex("#334155")
		lockBtn.Font = Enum.Font.GothamBold
		lockBtn.Text = if isLocked then "🔒 Verrouillé" else "🔓 Favori"
		lockBtn.TextColor3 = if isLocked then hex("#141B2D") else hex("#F8FAFC")
		lockBtn.TextScaled = true
		lockBtn.ZIndex = 25
		lockBtn.Parent = btnRow
		addCorner(lockBtn, 7)
		local lc = Instance.new("UITextSizeConstraint")
		lc.MinTextSize = 10
		lc.MaxTextSize = 12
		lc.Parent = lockBtn
		lockBtn.MouseButton1Click:Connect(function()
			self.callbacks.onToggleLock(c.id)
		end)

		local placeBtn = Instance.new("TextButton")
		placeBtn.Size = UDim2.new(0.34, -4, 1, 0)
		placeBtn.BackgroundColor3 = if isPlaced then hex("#475569") else hex("#22C55E")
		placeBtn.Font = Enum.Font.GothamBold
		placeBtn.Text = if isPlaced then "Retirer du terrain" else "Placer sur terrain"
		placeBtn.TextColor3 = Color3.new(1, 1, 1)
		placeBtn.TextScaled = true
		placeBtn.ZIndex = 25
		placeBtn.Parent = btnRow
		addCorner(placeBtn, 7)
		local pc = Instance.new("UITextSizeConstraint")
		pc.MinTextSize = 10
		pc.MaxTextSize = 12
		pc.Parent = placeBtn
		placeBtn.MouseButton1Click:Connect(function()
			if isPlaced then
				self.callbacks.onPlaceCreature(c.id, nil)
			else
				-- Trouve le premier slot libre 1..maxSlots
				local freeSlot: number? = nil
				for s = 1, maxSlots do
					if not slotOwnerMap[s] then
						freeSlot = s
						break
					end
				end
				if freeSlot then
					self.callbacks.onPlaceCreature(c.id, freeSlot)
				else
					self.slotPickerCreatureId = c.id
					self.callbacks.onToast("Tous les emplacements sont occupés : choisissez un emplacement pour échanger.", hex("#F59E0B"))
					self:_refresh()
				end
			end
		end)

		local moveBtn = Instance.new("TextButton")
		moveBtn.Size = UDim2.new(0.34, -4, 1, 0)
		moveBtn.BackgroundColor3 = hex("#0EA5E9")
		moveBtn.Font = Enum.Font.GothamBold
		moveBtn.Text = if self.slotPickerCreatureId == c.id then "Fermer slots ▲" else "Changer slot #"
		moveBtn.TextColor3 = Color3.new(1, 1, 1)
		moveBtn.TextScaled = true
		moveBtn.ZIndex = 25
		moveBtn.Parent = btnRow
		addCorner(moveBtn, 7)
		local mc = Instance.new("UITextSizeConstraint")
		mc.MinTextSize = 10
		mc.MaxTextSize = 12
		mc.Parent = moveBtn
		moveBtn.MouseButton1Click:Connect(function()
			if self.slotPickerCreatureId == c.id then
				self.slotPickerCreatureId = nil
			else
				self.slotPickerCreatureId = c.id
			end
			self:_refresh()
		end)

		-- Sélecteur rapide de slot (1..maxSlots) pour rapprocher facilement 2 conducteurs
		if self.slotPickerCreatureId == c.id then
			local picker = Instance.new("Frame")
			picker.Size = UDim2.new(1, 0, 0, 0)
			picker.AutomaticSize = Enum.AutomaticSize.Y
			picker.BackgroundColor3 = hex("#0F172A")
			picker.ZIndex = 25
			picker.Parent = card
			addCorner(picker, 8)
			local pp = Instance.new("UIPadding")
			pp.PaddingLeft = UDim.new(0, 6)
			pp.PaddingRight = UDim.new(0, 6)
			pp.PaddingTop = UDim.new(0, 6)
			pp.PaddingBottom = UDim.new(0, 6)
			pp.Parent = picker

			local pGrid = Instance.new("UIGridLayout")
			pGrid.CellSize = UDim2.new(0.25, -5, 0, 32)
			pGrid.CellPadding = UDim2.new(0, 5, 0, 5)
			pGrid.Parent = picker

			for slotIdx = 1, maxSlots do
				local occ = slotOwnerMap[slotIdx]
				local occDef = if occ then GameConfig.SPECIES[occ.speciesId] else nil
				local isHere = (c.slotIndex == slotIdx)
				local sBtn = Instance.new("TextButton")
				sBtn.BackgroundColor3 = if isHere then hex("#22C55E") elseif occ and occDef and occDef.isConductive then hex("#422006") else hex("#1E293B")
				sBtn.Font = Enum.Font.GothamBold
				local occTag = if isHere then "✓" elseif occDef then (if occDef.isConductive then "⚡" else string.sub(occDef.nameFr, 1, 4)) else "Libre"
				sBtn.Text = "#" .. tostring(slotIdx) .. " " .. occTag
				sBtn.TextColor3 = hex("#F8FAFC")
				sBtn.TextScaled = true
				sBtn.ZIndex = 26
				sBtn.Parent = picker
				addCorner(sBtn, 6)
				local sc2 = Instance.new("UITextSizeConstraint")
				sc2.MinTextSize = 9
				sc2.MaxTextSize = 11
				sc2.Parent = sBtn

				sBtn.MouseButton1Click:Connect(function()
					if isHere then
						return
					end
					self.slotPickerCreatureId = nil
					if isPlaced then
						self.callbacks.onMoveCreatureSlot(c.id, slotIdx)
					else
						self.callbacks.onPlaceCreature(c.id, slotIdx)
					end
				end)
			end
		end
	end
end

----------------------------------------------------------------------
-- ONGLET 2 : CARNET (12 Espèces + 6 Recettes/Pistes + Journal Lignées)
----------------------------------------------------------------------

function InventoryDexUI:_renderCodex()
	local codex = (self.state.profile and self.state.profile.codex) or {}
	local discoveredSpecies = codex.discoveredSpecies or {}
	local discoveredRecipes = codex.discoveredRecipes or {}
	local lineageLog = codex.lineageLog or {}

	local spCount = 0
	for _ in pairs(discoveredSpecies) do
		spCount += 1
	end
	local recCount = 0
	for _ in pairs(discoveredRecipes) do
		recCount += 1
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local summary = Instance.new("TextLabel")
	summary.Size = UDim2.new(1, 0, 0, 30)
	summary.BackgroundColor3 = hex("#1E293B")
	summary.Font = Enum.Font.GothamBold
	summary.Text = string.format("📖 Carnet : %d / 12 Espèces  •  %d / 6 Recettes découvertes", spCount, recCount)
	summary.TextColor3 = hex("#FDE68A")
	summary.TextSize = 14
	summary.LayoutOrder = nextOrder()
	summary.ZIndex = 23
	summary.Parent = self.scroll
	addCorner(summary, 8)

	-- Section 1 : Grille des 12 espèces
	local spHeader = Instance.new("TextLabel")
	spHeader.Size = UDim2.new(1, 0, 0, 22)
	spHeader.BackgroundTransparency = 1
	spHeader.Font = Enum.Font.GothamBold
	spHeader.Text = "Les 12 Espèces"
	spHeader.TextColor3 = hex("#F8FAFC")
	spHeader.TextSize = 14
	spHeader.TextXAlignment = Enum.TextXAlignment.Left
	spHeader.LayoutOrder = nextOrder()
	spHeader.ZIndex = 23
	spHeader.Parent = self.scroll

	local spGrid = Instance.new("Frame")
	spGrid.Size = UDim2.new(1, 0, 0, 0)
	spGrid.AutomaticSize = Enum.AutomaticSize.Y
	spGrid.BackgroundTransparency = 1
	spGrid.LayoutOrder = nextOrder()
	spGrid.ZIndex = 23
	spGrid.Parent = self.scroll
	local gL = Instance.new("UIGridLayout")
	gL.CellSize = UDim2.new(0.5, -5, 0, 120)
	gL.CellPadding = UDim2.new(0, 8, 0, 8)
	gL.SortOrder = Enum.SortOrder.LayoutOrder
	gL.Parent = spGrid

	for idx, spId in ipairs(GameConfig.SPECIES_ORDER) do
		local spDef = GameConfig.SPECIES[spId]
		local entry = discoveredSpecies[spId]
		local known = entry ~= nil

		local card = Instance.new("Frame")
		card.LayoutOrder = idx
		card.BackgroundColor3 = if known then hex("#1E293B") else hex("#141923")
		card.ZIndex = 24
		card.Parent = spGrid
		addCorner(card, 10)
		addStroke(card, if known then hex(spDef.primaryColorHex) else hex("#334155"), 1.5, 0.25)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.Parent = card

		local headRow = Instance.new("TextLabel")
		headRow.Size = UDim2.new(1, 0, 0, 20)
		headRow.BackgroundTransparency = 1
		headRow.Font = Enum.Font.GothamBold
		headRow.Text = if known
			then (spDef.nameFr .. (if spDef.isConductive then " ⚡" else "") .. " (" .. spDef.baseCoinsPerSec .. "/s)")
			else "❓ Espèce inconnue"
		headRow.TextColor3 = if known then hex(spDef.primaryColorHex) else hex("#64748B")
		headRow.TextScaled = true
		headRow.TextXAlignment = Enum.TextXAlignment.Left
		headRow.ZIndex = 25
		headRow.Parent = card
		local hc = Instance.new("UITextSizeConstraint")
		hc.MinTextSize = 10
		hc.MaxTextSize = 14
		hc.Parent = headRow

		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(1, 0, 0, 56)
		desc.Position = UDim2.new(0, 0, 0, 22)
		desc.BackgroundTransparency = 1
		desc.Font = Enum.Font.Gotham
		desc.Text = if known then spDef.description else ("Indice : " .. spDef.loreHint)
		desc.TextColor3 = if known then hex("#CBD5E1") else hex("#94A3B8")
		desc.TextSize = 11
		desc.TextWrapped = true
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.ZIndex = 25
		desc.Parent = card

		local footer = Instance.new("TextLabel")
		footer.Size = UDim2.new(1, 0, 0, 28)
		footer.Position = UDim2.new(0, 0, 1, -28)
		footer.BackgroundTransparency = 1
		footer.Font = Enum.Font.GothamSemibold
		if known then
			local mutIcons = {}
			local seenM = entry.mutationsSeen or {}
			for _, mId in ipairs(GameConfig.MUTATION_ORDER) do
				local mDef = GameConfig.MUTATIONS[mId]
				table.insert(mutIcons, if seenM[mId] then mDef.icon else "·")
			end
			local seenSz = entry.sizesSeen or {}
			local szParts = {}
			for _, szId in ipairs(GameConfig.SIZE_ORDER) do
				if seenSz[szId] then
					table.insert(szParts, string.sub(GameConfig.SIZES[szId].nameFr, 1, 1))
				end
			end
			footer.Text = string.format(
				"Vus: %d • Max G%d • %s • T:[%s]",
				tonumber(entry.count) or 1,
				tonumber(entry.highestGeneration) or 1,
				table.concat(mutIcons, ""),
				table.concat(szParts, "/")
			)
			footer.TextColor3 = hex("#FDE68A")
		else
			footer.Text = "Silhouette non découverte"
			footer.TextColor3 = hex("#475569")
		end
		footer.TextScaled = true
		footer.TextXAlignment = Enum.TextXAlignment.Left
		footer.ZIndex = 25
		footer.Parent = card
		local fc = Instance.new("UITextSizeConstraint")
		fc.MinTextSize = 9
		fc.MaxTextSize = 11
		fc.Parent = footer
	end

	-- Section 2 : Les 6 Recettes & Pistes
	local recHeader = Instance.new("TextLabel")
	recHeader.Size = UDim2.new(1, 0, 0, 22)
	recHeader.BackgroundTransparency = 1
	recHeader.Font = Enum.Font.GothamBold
	recHeader.Text = "Les 6 Recettes de Fusion & Pistes"
	recHeader.TextColor3 = hex("#F8FAFC")
	recHeader.TextSize = 14
	recHeader.TextXAlignment = Enum.TextXAlignment.Left
	recHeader.LayoutOrder = nextOrder()
	recHeader.ZIndex = 23
	recHeader.Parent = self.scroll

	for _, recId in ipairs(GameConfig.RECIPE_ORDER) do
		local rec = GameConfig.RECIPES[recId]
		local known = discoveredRecipes[recId] == true
		local spA = GameConfig.SPECIES[rec.parentA]
		local spB = GameConfig.SPECIES[rec.parentB]
		local spRes = GameConfig.SPECIES[rec.resultSpeciesId]

		local rCard = Instance.new("TextLabel")
		rCard.Size = UDim2.new(1, 0, 0, 0)
		rCard.AutomaticSize = Enum.AutomaticSize.Y
		rCard.BackgroundColor3 = if known then hex("#1B2D26") else hex("#1E293B")
		rCard.Font = Enum.Font.GothamSemibold
		rCard.Text = if known
			then string.format(
				"✓ [Palier %d] %s + %s → %s (%d %%)",
				rec.tier,
				spA.nameFr,
				spB.nameFr,
				spRes.nameFr,
				math.floor(rec.targetWeightBps / 100)
			)
			else string.format("? [Palier %d] Piste : %s", rec.tier, rec.hintFr)
		rCard.TextColor3 = if known then hex("#86EFAC") else hex("#CBD5E1")
		rCard.TextSize = 12
		rCard.TextWrapped = true
		rCard.TextXAlignment = Enum.TextXAlignment.Left
		rCard.LayoutOrder = nextOrder()
		rCard.ZIndex = 24
		rCard.Parent = self.scroll
		addCorner(rCard, 8)
		local rp = Instance.new("UIPadding")
		rp.PaddingLeft = UDim.new(0, 10)
		rp.PaddingRight = UDim.new(0, 10)
		rp.PaddingTop = UDim.new(0, 7)
		rp.PaddingBottom = UDim.new(0, 7)
		rp.Parent = rCard
	end

	-- Piste clé : Arc conducteur & Blizzard
	for _, clueKey in ipairs({ "clue_arc_electric", "clue_blizzard_frozen", "clue_multi_mutation" }) do
		local cl = GameConfig.CLUES[clueKey]
		if cl then
			local clCard = Instance.new("TextLabel")
			clCard.Size = UDim2.new(1, 0, 0, 0)
			clCard.AutomaticSize = Enum.AutomaticSize.Y
			clCard.BackgroundColor3 = hex("#1E293B")
			clCard.Font = Enum.Font.GothamMedium
			clCard.Text = "💡 " .. cl.titleFr .. " : " .. cl.textFr
			clCard.TextColor3 = hex("#7DD3FC")
			clCard.TextSize = 12
			clCard.TextWrapped = true
			clCard.TextXAlignment = Enum.TextXAlignment.Left
			clCard.LayoutOrder = nextOrder()
			clCard.ZIndex = 24
			clCard.Parent = self.scroll
			addCorner(clCard, 8)
			local cp = Instance.new("UIPadding")
			cp.PaddingLeft = UDim.new(0, 10)
			cp.PaddingRight = UDim.new(0, 10)
			cp.PaddingTop = UDim.new(0, 7)
			cp.PaddingBottom = UDim.new(0, 7)
			cp.Parent = clCard
		end
	end

	-- Section 3 : Journal des lignées (lineageLog)
	local linHeader = Instance.new("TextLabel")
	linHeader.Size = UDim2.new(1, 0, 0, 22)
	linHeader.BackgroundTransparency = 1
	linHeader.Font = Enum.Font.GothamBold
	linHeader.Text = "Journal des Lignées (conservé après fusion)"
	linHeader.TextColor3 = hex("#F8FAFC")
	linHeader.TextSize = 14
	linHeader.TextXAlignment = Enum.TextXAlignment.Left
	linHeader.LayoutOrder = nextOrder()
	linHeader.ZIndex = 23
	linHeader.Parent = self.scroll

	local entries = {}
	for cid, data in pairs(lineageLog) do
		table.insert(entries, { id = cid, data = data })
	end
	table.sort(entries, function(a, b)
		return (tonumber(a.data.createdAt) or 0) > (tonumber(b.data.createdAt) or 0)
	end)

	if #entries == 0 then
		local emptyL = Instance.new("TextLabel")
		emptyL.Size = UDim2.new(1, 0, 0, 28)
		emptyL.BackgroundTransparency = 1
		emptyL.Font = Enum.Font.Gotham
		emptyL.Text = "Aucune fusion enregistrée pour l'instant. Lancez votre 1re fusion au Laboratoire !"
		emptyL.TextColor3 = hex("#94A3B8")
		emptyL.TextSize = 12
		emptyL.TextWrapped = true
		emptyL.TextXAlignment = Enum.TextXAlignment.Left
		emptyL.LayoutOrder = nextOrder()
		emptyL.ZIndex = 23
		emptyL.Parent = self.scroll
	else
		for i = 1, math.min(#entries, 25) do
			local d = entries[i].data
			local sp = GameConfig.SPECIES[d.speciesId]
			local pSp = d.parentSpecies or {}
			local pA = if pSp[1] and GameConfig.SPECIES[pSp[1]] then GameConfig.SPECIES[pSp[1]].nameFr else "?"
			local pB = if pSp[2] and GameConfig.SPECIES[pSp[2]] then GameConfig.SPECIES[pSp[2]].nameFr else "?"
			local mIcons = {}
			for _, mId in ipairs(d.mutations or {}) do
				local mDef = GameConfig.MUTATIONS[mId]
				if mDef then
					table.insert(mIcons, mDef.icon .. mDef.nameFr)
				end
			end
			local szDef = GameConfig.SIZES[d.size or "Normal"]

			local lineLbl = Instance.new("TextLabel")
			lineLbl.Size = UDim2.new(1, 0, 0, 0)
			lineLbl.AutomaticSize = Enum.AutomaticSize.Y
			lineLbl.BackgroundColor3 = hex("#1B253A")
			lineLbl.Font = Enum.Font.GothamMedium
			lineLbl.Text = string.format(
				"• %s (G%d, %s) ← %s × %s%s",
				if sp then sp.nameFr else tostring(d.speciesId),
				tonumber(d.generation) or 2,
				if szDef then szDef.nameFr else "Normale",
				pA,
				pB,
				if #mIcons > 0 then ("  [" .. table.concat(mIcons, " ") .. "]") else ""
			)
			lineLbl.TextColor3 = hex("#E2E8F0")
			lineLbl.TextSize = 12
			lineLbl.TextWrapped = true
			lineLbl.TextXAlignment = Enum.TextXAlignment.Left
			lineLbl.LayoutOrder = nextOrder()
			lineLbl.ZIndex = 24
			lineLbl.Parent = self.scroll
			addCorner(lineLbl, 7)
			local lp = Instance.new("UIPadding")
			lp.PaddingLeft = UDim.new(0, 8)
			lp.PaddingRight = UDim.new(0, 8)
			lp.PaddingTop = UDim.new(0, 5)
			lp.PaddingBottom = UDim.new(0, 5)
			lp.Parent = lineLbl
		end
	end
end

----------------------------------------------------------------------
-- ONGLET 3 : VOISINS (Visiter + Inspection lecture seule + Admirer ✨)
----------------------------------------------------------------------

function InventoryDexUI:_renderNeighbors()
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Liste des autres joueurs présents
	local neighborMap: { [number]: { userId: number, name: string, plotIndex: number?, coinsPerSec: string? } } = {}
	for _, n in ipairs(self.state.neighbors or self.state.plots or {}) do
		local uid = tonumber(n.ownerUserId or n.userId)
		if uid and uid ~= 0 and uid ~= LocalPlayer.UserId then
			neighborMap[uid] = {
				userId = uid,
				name = tostring(n.ownerName or n.displayName or ("Joueur " .. tostring(uid))),
				plotIndex = tonumber(n.plotIndex),
				coinsPerSec = n.coinsPerSec,
			}
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.UserId ~= LocalPlayer.UserId and not neighborMap[plr.UserId] then
			neighborMap[plr.UserId] = {
				userId = plr.UserId,
				name = plr.DisplayName or plr.Name,
				plotIndex = nil,
				coinsPerSec = nil,
			}
		end
	end

	local neighbors = {}
	for _, entry in pairs(neighborMap) do
		table.insert(neighbors, entry)
	end

	local intro = Instance.new("TextLabel")
	intro.Size = UDim2.new(1, 0, 0, 0)
	intro.AutomaticSize = Enum.AutomaticSize.Y
	intro.BackgroundTransparency = 1
	intro.Font = Enum.Font.GothamMedium
	intro.Text = "Visitez les terrains voisins et inspectez leurs lignées en lecture seule (aucune action de modification n'est possible sur le terrain d'un autre joueur)."
	intro.TextColor3 = hex("#94A3B8")
	intro.TextSize = 12
	intro.TextWrapped = true
	intro.TextXAlignment = Enum.TextXAlignment.Left
	intro.LayoutOrder = nextOrder()
	intro.ZIndex = 23
	intro.Parent = self.scroll

	if #neighbors == 0 then
		local solo = Instance.new("TextLabel")
		solo.Size = UDim2.new(1, 0, 0, 44)
		solo.BackgroundColor3 = hex("#1E293B")
		solo.Font = Enum.Font.GothamSemibold
		solo.Text = "Vous êtes actuellement seul sur ce serveur. Les autres joueurs apparaîtront ici dès leur arrivée !"
		solo.TextColor3 = hex("#CBD5E1")
		solo.TextSize = 13
		solo.TextWrapped = true
		solo.LayoutOrder = nextOrder()
		solo.ZIndex = 23
		solo.Parent = self.scroll
		addCorner(solo, 9)
	else
		for _, nb in ipairs(neighbors) do
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, 0, 0, 62)
			card.BackgroundColor3 = hex("#1E293B")
			card.LayoutOrder = nextOrder()
			card.ZIndex = 23
			card.Parent = self.scroll
			addCorner(card, 10)
			addStroke(card, hex("#334155"), 1.3, 0.25)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0.48, 0, 1, 0)
			lbl.Position = UDim2.new(0, 10, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.Text = "🏡 " .. nb.name .. (if nb.plotIndex then ("\nTerrain #" .. tostring(nb.plotIndex)) else "")
			lbl.TextColor3 = hex("#F8FAFC")
			lbl.TextSize = 13
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.ZIndex = 24
			lbl.Parent = card

			local visitBtn = Instance.new("TextButton")
			visitBtn.Size = UDim2.new(0.22, -4, 0, 36)
			visitBtn.Position = UDim2.new(0.5, 0, 0.5, -18)
			visitBtn.BackgroundColor3 = hex("#0EA5E9")
			visitBtn.Font = Enum.Font.GothamBold
			visitBtn.Text = "Visiter"
			visitBtn.TextColor3 = Color3.new(1, 1, 1)
			visitBtn.TextSize = 12
			visitBtn.ZIndex = 24
			visitBtn.Parent = card
			addCorner(visitBtn, 8)
			visitBtn.MouseButton1Click:Connect(function()
				self:close()
				self.callbacks.onVisitPlot(nb.plotIndex or 1, nb.userId)
			end)

			local inspBtn = Instance.new("TextButton")
			inspBtn.Size = UDim2.new(0.26, -8, 0, 36)
			inspBtn.Position = UDim2.new(0.73, 4, 0.5, -18)
			inspBtn.BackgroundColor3 = hex("#7C3AED")
			inspBtn.Font = Enum.Font.GothamBold
			inspBtn.Text = "Inspecter"
			inspBtn.TextColor3 = Color3.new(1, 1, 1)
			inspBtn.TextSize = 12
			inspBtn.ZIndex = 24
			inspBtn.Parent = card
			addCorner(inspBtn, 8)
			inspBtn.MouseButton1Click:Connect(function()
				self:_loadNeighborInspection(nb.userId)
			end)
		end
	end

	-- Fiche d'inspection lecture seule
	local insp = self.inspectedNeighborData
	if insp then
		local box = Instance.new("Frame")
		box.Size = UDim2.new(1, 0, 0, 0)
		box.AutomaticSize = Enum.AutomaticSize.Y
		box.BackgroundColor3 = hex("#172033")
		box.LayoutOrder = nextOrder()
		box.ZIndex = 23
		box.Parent = self.scroll
		addCorner(box, 12)
		addStroke(box, hex("#6FD8FF"), 1.6, 0.2)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.PaddingTop = UDim.new(0, 10)
		pad.PaddingBottom = UDim.new(0, 12)
		pad.Parent = box

		local bL = Instance.new("UIListLayout")
		bL.FillDirection = Enum.FillDirection.Vertical
		bL.Padding = UDim.new(0, 6)
		bL.Parent = box

		if insp.loading then
			local ld = Instance.new("TextLabel")
			ld.Size = UDim2.new(1, 0, 0, 28)
			ld.BackgroundTransparency = 1
			ld.Font = Enum.Font.GothamMedium
			ld.Text = "Chargement du terrain voisin..."
			ld.TextColor3 = hex("#7DD3FC")
			ld.TextSize = 13
			ld.ZIndex = 24
			ld.Parent = box
		elseif insp.errorMsg then
			local er = Instance.new("TextLabel")
			er.Size = UDim2.new(1, 0, 0, 28)
			er.BackgroundTransparency = 1
			er.Font = Enum.Font.GothamBold
			er.Text = tostring(insp.errorMsg)
			er.TextColor3 = hex("#F87171")
			er.TextSize = 13
			er.ZIndex = 24
			er.Parent = box
		else
			local ownerName = tostring(insp.ownerName or insp.displayName or "Voisin")
			local wDef = GameConfig.WEATHER[tostring(insp.effectiveWeather or "clear")] or GameConfig.WEATHER.clear
			local spDisc = tonumber(insp.discoveredSpeciesCount)
			local recDisc = tonumber(insp.discoveredRecipesCount)
			local extraMeta = if spDisc ~= nil
				then string.format("Carnet : %d/12 espèces • %d/6 recettes • Météo : %s", spDisc, recDisc or 0, wDef.nameFr)
				else ("Revenu : +" .. BigInt.formatCompactFloor(parseBig(insp.coinsPerSec or insp.activeCoinsPerSec or "0")) .. "/s")

			local headerLbl = Instance.new("TextLabel")
			headerLbl.Size = UDim2.new(1, 0, 0, 26)
			headerLbl.BackgroundTransparency = 1
			headerLbl.Font = Enum.Font.GothamBold
			headerLbl.Text = string.format("🔍 Terrain de %s (Lecture seule) • %s", ownerName, extraMeta)
			headerLbl.TextColor3 = hex("#7DD3FC")
			headerLbl.TextScaled = true
			headerLbl.TextXAlignment = Enum.TextXAlignment.Left
			headerLbl.ZIndex = 24
			headerLbl.Parent = box
			local hc = Instance.new("UITextSizeConstraint")
			hc.MinTextSize = 10
			hc.MaxTextSize = 14
			hc.Parent = headerLbl

			local placed = insp.placedCreatures or insp.creatures or {}
			if #placed == 0 then
				local none = Instance.new("TextLabel")
				none.Size = UDim2.new(1, 0, 0, 24)
				none.BackgroundTransparency = 1
				none.Font = Enum.Font.Gotham
				none.Text = "Aucune créature placée sur ce terrain."
				none.TextColor3 = hex("#94A3B8")
				none.TextSize = 12
				none.ZIndex = 24
				none.Parent = box
			else
				for _, cr in ipairs(placed) do
					local sp = GameConfig.SPECIES[cr.speciesId]
					local sz = GameConfig.SIZES[cr.size or "Normal"]
					local mParts = {}
					for _, mId in ipairs(cr.mutations or {}) do
						local mDef = GameConfig.MUTATIONS[mId]
						if mDef then
							table.insert(mParts, mDef.icon .. mDef.nameFr)
						end
					end
					local pText = ""
					if cr.parentSpecies and #cr.parentSpecies == 2 then
						local p1 = GameConfig.SPECIES[cr.parentSpecies[1]]
						local p2 = GameConfig.SPECIES[cr.parentSpecies[2]]
						pText = string.format(" (Né de %s × %s)", if p1 then p1.nameFr else cr.parentSpecies[1], if p2 then p2.nameFr else cr.parentSpecies[2])
					end

					local row = Instance.new("Frame")
					row.Size = UDim2.new(1, 0, 0, 44)
					row.BackgroundColor3 = hex("#1E293B")
					row.ZIndex = 24
					row.Parent = box
					addCorner(row, 8)

					local info = Instance.new("TextLabel")
					info.Size = UDim2.new(0.7, -8, 1, 0)
					info.Position = UDim2.new(0, 8, 0, 0)
					info.BackgroundTransparency = 1
					info.Font = Enum.Font.GothamMedium
					info.Text = string.format(
						"%s G%d • %s%s\n%s",
						if sp then sp.nameFr else tostring(cr.speciesId),
						tonumber(cr.generation) or 1,
						if sz then sz.nameFr else "Normale",
						pText,
						if #mParts > 0 then table.concat(mParts, " ") else "Standard"
					)
					info.TextColor3 = hex("#E2E8F0")
					info.TextSize = 11
					info.TextWrapped = true
					info.TextXAlignment = Enum.TextXAlignment.Left
					info.ZIndex = 25
					info.Parent = row

					local admireBtn = Instance.new("TextButton")
					admireBtn.Size = UDim2.new(0.28, -8, 0, 32)
					admireBtn.Position = UDim2.new(0.72, 2, 0.5, -16)
					admireBtn.BackgroundColor3 = hex("#F59E0B")
					admireBtn.Font = Enum.Font.GothamBold
					admireBtn.Text = "Admirer ✨"
					admireBtn.TextColor3 = hex("#141B2D")
					admireBtn.TextSize = 12
					admireBtn.ZIndex = 25
					admireBtn.Parent = row
					addCorner(admireBtn, 7)
					admireBtn.MouseButton1Click:Connect(function()
						local now = os.clock()
						if now - self.lastAdmireAt < 5 then
							self.callbacks.onToast("✨ Patientez quelques secondes avant d'admirer à nouveau.", hex("#F59E0B"))
							return
						end
						self.lastAdmireAt = now
						self.callbacks.onAdmireCreature(cr.id, tonumber(insp.plotIndex))
						self.callbacks.onToast("✨ Vous admirez " .. (if sp then sp.nameFr else "cette créature") .. " !", hex("#FDE68A"))
					end)
				end
			end

			local recentLin = insp.recentLineages or {}
			if #recentLin > 0 then
				local lHead = Instance.new("TextLabel")
				lHead.Size = UDim2.new(1, 0, 0, 20)
				lHead.BackgroundTransparency = 1
				lHead.Font = Enum.Font.GothamBold
				lHead.Text = "Lignées récentes de " .. ownerName .. " :"
				lHead.TextColor3 = hex("#C4B5FD")
				lHead.TextSize = 12
				lHead.TextXAlignment = Enum.TextXAlignment.Left
				lHead.ZIndex = 24
				lHead.Parent = box

				for i = 1, math.min(#recentLin, 8) do
					local entry = recentLin[i]
					local sp = GameConfig.SPECIES[entry.speciesId]
					local pSp = entry.parentSpecies or {}
					local p1 = if pSp[1] and GameConfig.SPECIES[pSp[1]] then GameConfig.SPECIES[pSp[1]].nameFr else "?"
					local p2 = if pSp[2] and GameConfig.SPECIES[pSp[2]] then GameConfig.SPECIES[pSp[2]].nameFr else "?"
					local lLine = Instance.new("TextLabel")
					lLine.Size = UDim2.new(1, 0, 0, 18)
					lLine.BackgroundTransparency = 1
					lLine.Font = Enum.Font.Gotham
					lLine.Text = string.format(
						"  • %s (G%d) ← %s × %s",
						if sp then sp.nameFr else tostring(entry.speciesId),
						tonumber(entry.generation) or 2,
						p1,
						p2
					)
					lLine.TextColor3 = hex("#CBD5E1")
					lLine.TextSize = 11
					lLine.TextXAlignment = Enum.TextXAlignment.Left
					lLine.ZIndex = 24
					lLine.Parent = box
				end
			end
		end
	end
end

return InventoryDexUI
