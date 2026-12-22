--!strict
--[[
	ShopPlotUI.luau
	Boutique & Terrain à 4 onglets :
	- Œufs : éclosion directe des œufs prêts, filet anti-softlock gratuit, 3 œufs permanents avec probabilités & coûts Ceil stricts.
	- Terrain & Évolutions : Emplacements (4->12), Couveuse (1->15), Amplificateur de Lignée (0->20),
	  Résonance (0->50 jusqu'à Vg+), et Technologies Post-Dc (Zone 2, Stabilisateur + Tiers, Bi-Climat).
	- Météo & Balise : cycle global/local, explication du moment signature Orage + 2 conducteurs (5 % -> 50 %),
	  déclenchement Micro-Orage / Micro-Blizzard / Tempête Boréale.
	- Légende : tableau complet des abréviations K -> Vg -> 1e66+.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))

local ShopPlotUI = {}
ShopPlotUI.__index = ShopPlotUI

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

function ShopPlotUI.new(screenGui: ScreenGui, callbacks: {
	onBuyEgg: (eggId: string) -> (),
	onHatchEgg: (eggInstanceId: string) -> (),
	onBuyUpgrade: (upgradeId: string) -> (),
	onActivateBeacon: (weatherType: string) -> (),
	onToast: (msg: string, color: Color3?) -> (),
	onClosed: () -> (),
})
	local self = setmetatable({}, ShopPlotUI)
	self.gui = screenGui
	self.callbacks = callbacks
	self.state = nil :: any
	self.activeTab = "eggs"
	self.lastRefreshAt = 0

	self:_buildWindow()
	return self
end

function ShopPlotUI:_buildWindow()
	local overlay = Instance.new("Frame")
	overlay.Name = "ShopPlotOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.45
	overlay.Visible = false
	overlay.ZIndex = 20
	overlay.Parent = self.gui

	local win = Instance.new("Frame")
	win.Name = "ShopPlotWindow"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.94, 0, 0.86, 0)
	win.BackgroundColor3 = hex("#141B2D")
	win.BorderSizePixel = 0
	win.ZIndex = 21
	win.Parent = overlay
	addCorner(win, 14)
	addStroke(win, hex("#4FBF67"), 2, 0.2)

	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(300, 290)
	sc.MaxSize = Vector2.new(880, 620)
	sc.Parent = win

	-- Header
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
	title.Text = "🛒 Boutique, Terrain & Météo"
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

	-- Onglets (4)
	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.new(0, 10, 0, 54)
	tabBar.Size = UDim2.new(1, -20, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 22
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 5)
	tabLayout.Parent = tabBar

	local tabs = {
		{ id = "eggs", label = "🥚 Œufs" },
		{ id = "upgrades", label = "⬆ Terrain" },
		{ id = "weather", label = "⛈ Météo" },
		{ id = "legend", label = "🔢 Légende" },
	}
	self.tabButtons = {} :: { [string]: TextButton }
	for _, t in ipairs(tabs) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.25, -4, 1, 0)
		btn.BackgroundColor3 = hex("#1E293B")
		btn.Font = Enum.Font.GothamBold
		btn.Text = t.label
		btn.TextColor3 = hex("#E2E8F0")
		btn.TextScaled = true
		btn.ZIndex = 23
		btn.Parent = tabBar
		addCorner(btn, 8)
		local c = Instance.new("UITextSizeConstraint")
		c.MinTextSize = 10
		c.MaxTextSize = 14
		c.Parent = btn

		btn.MouseButton1Click:Connect(function()
			self.activeTab = t.id
			self:_refresh()
		end)
		self.tabButtons[t.id] = btn
	end

	-- Scrollable content
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ShopScroll"
	scroll.Position = UDim2.new(0, 0, 0, 98)
	scroll.Size = UDim2.new(1, 0, 1, -102)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = hex("#4FBF67")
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

function ShopPlotUI:isOpen(): boolean
	return self.overlay.Visible
end

function ShopPlotUI:open(state: { [string]: any }, tabName: string?)
	self.state = state
	if tabName then
		self.activeTab = tabName
	end
	self.overlay.Visible = true
	self:_refresh()
end

function ShopPlotUI:close()
	self.overlay.Visible = false
	self.callbacks.onClosed()
end

function ShopPlotUI:updateState(state: { [string]: any }, forceRefresh: boolean?)
	self.state = state
	if not self.overlay.Visible then
		return
	end
	-- Évite de détruire les boutons 1x/s si l'utilisateur n'est pas sur l'onglet à compte à rebours, sauf si forceRefresh
	local now = os.clock()
	if forceRefresh or self.activeTab == "eggs" or self.activeTab == "weather" or (now - self.lastRefreshAt >= 1.5) then
		self:_refresh()
	end
end

function ShopPlotUI:_refresh()
	self.lastRefreshAt = os.clock()
	for id, btn in pairs(self.tabButtons) do
		local active = (id == self.activeTab)
		btn.BackgroundColor3 = if active then hex("#16A34A") else hex("#1E293B")
		btn.TextColor3 = if active then Color3.new(1, 1, 1) else hex("#CBD5E1")
	end

	clearContent(self.scroll)
	if not self.state or not self.state.profile then
		return
	end

	if self.activeTab == "eggs" then
		self:_renderEggsTab()
	elseif self.activeTab == "upgrades" then
		self:_renderUpgradesTab()
	elseif self.activeTab == "weather" then
		self:_renderWeatherTab()
	else
		self:_renderLegendTab()
	end
end

----------------------------------------------------------------------
-- ONGLET 1 : BOUTIQUE D'ŒUFS & COUVEUSES
----------------------------------------------------------------------

function ShopPlotUI:_renderEggsTab()
	local profile = self.state.profile
	local balanceBi = parseBig(profile.coins)
	local pendingEggs = profile.pendingEggs or {}
	local creatures = profile.creatures or {}
	local maxInc = if profile.upgrades and profile.upgrades.dualMutationZone == true then 2 else 1
	local nowSec = tonumber(self.state.serverTime) or os.time()

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Couveuses en cours (éclosion directe)
	local incUsed = 0
	for _, egg in ipairs(pendingEggs) do
		if egg.placedInIncubator ~= nil then
			incUsed += 1
		end
	end

	if #pendingEggs > 0 then
		local incHeader = Instance.new("TextLabel")
		incHeader.Size = UDim2.new(1, 0, 0, 22)
		incHeader.BackgroundTransparency = 1
		incHeader.Font = Enum.Font.GothamBold
		incHeader.Text = string.format("🥚 Vos œufs en couveuse (%d / %d) :", incUsed, maxInc)
		incHeader.TextColor3 = hex("#FDE68A")
		incHeader.TextSize = 14
		incHeader.TextXAlignment = Enum.TextXAlignment.Left
		incHeader.LayoutOrder = nextOrder()
		incHeader.ZIndex = 23
		incHeader.Parent = self.scroll

		for _, egg in ipairs(pendingEggs) do
			local eggDef = GameConfig.EGGS[egg.eggId]
			local inIncubator = egg.placedInIncubator ~= nil
			local rem = math.max(0, (tonumber(egg.readyAt) or 0) - nowSec)
			local ready = inIncubator and (rem <= 0)
			local charged = egg.arcChargedSnapshot == true

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, 0, 0, 56)
			card.BackgroundColor3 = if ready then hex("#1B3326") else hex("#1E293B")
			card.LayoutOrder = nextOrder()
			card.ZIndex = 23
			card.Parent = self.scroll
			addCorner(card, 10)
			addStroke(card, if charged then hex("#FFE14D") elseif ready then hex("#22C55E") else hex("#334155"), 1.6, 0.2)

			local statusLine = if not inIncubator
				then "En file d'attente (éclorez le 1er œuf d'abord)"
				elseif ready then "Prêt à éclore !"
				else ("Incubation : " .. tostring(rem) .. " s restantes")
			local locLabel = if inIncubator then ("Couveuse #" .. tostring(egg.placedInIncubator)) else "Réserve"

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0.62, -10, 1, 0)
			lbl.Position = UDim2.new(0, 10, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.Text = string.format(
				"%s (%s)%s\n%s",
				if eggDef then eggDef.nameFr else tostring(egg.eggId),
				locLabel,
				if charged then " ⚡ Arc 50 %" else "",
				statusLine
			)
			lbl.TextColor3 = if ready then hex("#86EFAC") else hex("#E2E8F0")
			lbl.TextSize = 12
			lbl.TextWrapped = true
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.ZIndex = 24
			lbl.Parent = card

			local hatchBtn = Instance.new("TextButton")
			hatchBtn.Size = UDim2.new(0.35, -10, 0, 38)
			hatchBtn.Position = UDim2.new(0.65, 0, 0.5, -19)
			hatchBtn.BackgroundColor3 = if ready then hex("#22C55E") else hex("#334155")
			hatchBtn.Active = ready
			hatchBtn.AutoButtonColor = ready
			hatchBtn.Font = Enum.Font.GothamBold
			hatchBtn.Text = if not inIncubator then "En attente" elseif ready then "🥚 Éclore !" else (tostring(rem) .. " s")
			hatchBtn.TextColor3 = if ready then Color3.new(1, 1, 1) else hex("#94A3B8")
			hatchBtn.TextSize = 13
			hatchBtn.ZIndex = 24
			hatchBtn.Parent = card
			addCorner(hatchBtn, 8)
			hatchBtn.MouseButton1Click:Connect(function()
				if ready then
					self.callbacks.onHatchEgg(egg.eggInstanceId)
				end
			end)
		end
	end

	-- Filet de sécurité gratuit anti-softlock
	local meadowCostBi = parseBig(GameConfig.EGGS.egg_meadow.cost)
	local isSafetyEligible = (#creatures == 0) and (#pendingEggs == 0) and (not BigInt.gte(balanceBi, meadowCostBi))
	if isSafetyEligible then
		local safetyCard = Instance.new("Frame")
		safetyCard.Size = UDim2.new(1, 0, 0, 62)
		safetyCard.BackgroundColor3 = hex("#1E3A5F")
		safetyCard.LayoutOrder = nextOrder()
		safetyCard.ZIndex = 23
		safetyCard.Parent = self.scroll
		addCorner(safetyCard, 10)
		addStroke(safetyCard, hex("#3AD6FF"), 2, 0.1)

		local sLbl = Instance.new("TextLabel")
		sLbl.Size = UDim2.new(0.62, -10, 1, 0)
		sLbl.Position = UDim2.new(0, 10, 0, 0)
		sLbl.BackgroundTransparency = 1
		sLbl.Font = Enum.Font.GothamBold
		sLbl.Text = "🛟 Filet de sécurité anti-blocage\nObtenez un Œuf de Clairière GRATUIT (5 s) !"
		sLbl.TextColor3 = hex("#7DD3FC")
		sLbl.TextSize = 12
		sLbl.TextWrapped = true
		sLbl.TextXAlignment = Enum.TextXAlignment.Left
		sLbl.ZIndex = 24
		sLbl.Parent = safetyCard

		local sBtn = Instance.new("TextButton")
		sBtn.Size = UDim2.new(0.35, -10, 0, 38)
		sBtn.Position = UDim2.new(0.65, 0, 0.5, -19)
		sBtn.BackgroundColor3 = hex("#0EA5E9")
		sBtn.Font = Enum.Font.GothamBold
		sBtn.Text = "Prendre Gratuit"
		sBtn.TextColor3 = Color3.new(1, 1, 1)
		sBtn.TextSize = 13
		sBtn.ZIndex = 24
		sBtn.Parent = safetyCard
		addCorner(sBtn, 8)
		sBtn.MouseButton1Click:Connect(function()
			self.callbacks.onBuyEgg("egg_meadow")
		end)
	end

	-- Les 3 œufs permanents
	local shopHeader = Instance.new("TextLabel")
	shopHeader.Size = UDim2.new(1, 0, 0, 22)
	shopHeader.BackgroundTransparency = 1
	shopHeader.Font = Enum.Font.GothamBold
	shopHeader.Text = "Boutique d'Œufs (tous disponibles en permanence) :"
	shopHeader.TextColor3 = hex("#F8FAFC")
	shopHeader.TextSize = 14
	shopHeader.TextXAlignment = Enum.TextXAlignment.Left
	shopHeader.LayoutOrder = nextOrder()
	shopHeader.ZIndex = 23
	shopHeader.Parent = self.scroll

	local eggColors: { [string]: Color3 } = {
		egg_meadow = hex("#4FBF67"),
		egg_storm = hex("#FFE14D"),
		egg_abyss = hex("#A66BFF"),
	}

	local hasFreeInc = incUsed < maxInc
	for _, eggId in ipairs(GameConfig.EGG_ORDER) do
		local eggDef = GameConfig.EGGS[eggId]
		local costBi = parseBig(eggDef.cost)
		local freeNow = (eggId == "egg_meadow" and isSafetyEligible)
		local canAfford = freeNow or BigInt.gte(balanceBi, costBi)
		local canBuy = canAfford and hasFreeInc

		local poolParts = {}
		for _, entry in ipairs(eggDef.pool) do
			local sp = GameConfig.SPECIES[entry.speciesId]
			local spName = if sp then sp.nameFr else entry.speciesId
			local cond = if sp and sp.isConductive then " ⚡" else ""
			table.insert(poolParts, string.format("%s%s (%d %%)", spName, cond, math.floor(entry.weightBps / 100)))
		end

		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = hex("#1E293B")
		card.LayoutOrder = nextOrder()
		card.ZIndex = 23
		card.Parent = self.scroll
		addCorner(card, 11)
		addStroke(card, eggColors[eggId] or hex("#334155"), 1.6, 0.25)

		local cPad = Instance.new("UIPadding")
		cPad.PaddingLeft = UDim.new(0, 12)
		cPad.PaddingRight = UDim.new(0, 12)
		cPad.PaddingTop = UDim.new(0, 10)
		cPad.PaddingBottom = UDim.new(0, 10)
		cPad.Parent = card

		local cL = Instance.new("UIListLayout")
		cL.FillDirection = Enum.FillDirection.Vertical
		cL.Padding = UDim.new(0, 6)
		cL.Parent = card

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Size = UDim2.new(1, 0, 0, 22)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = Enum.Font.GothamBold
		titleLbl.Text = string.format("🥚 %s  •  %s  •  Base %d s", eggDef.nameFr, eggDef.themeFr, eggDef.incubationSeconds)
		titleLbl.TextColor3 = eggColors[eggId] or hex("#F8FAFC")
		titleLbl.TextScaled = true
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.ZIndex = 24
		titleLbl.Parent = card
		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 11
		tc.MaxTextSize = 15
		tc.Parent = titleLbl

		local poolLbl = Instance.new("TextLabel")
		poolLbl.Size = UDim2.new(1, 0, 0, 0)
		poolLbl.AutomaticSize = Enum.AutomaticSize.Y
		poolLbl.BackgroundTransparency = 1
		poolLbl.Font = Enum.Font.GothamMedium
		poolLbl.Text = "Espèces (100 %) : " .. table.concat(poolParts, "  •  ")
		poolLbl.TextColor3 = hex("#CBD5E1")
		poolLbl.TextSize = 12
		poolLbl.TextWrapped = true
		poolLbl.TextXAlignment = Enum.TextXAlignment.Left
		poolLbl.ZIndex = 24
		poolLbl.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.Size = UDim2.new(1, 0, 0, 38)
		buyBtn.BackgroundColor3 = if canBuy then hex("#22C55E") else hex("#334155")
		buyBtn.Active = canBuy
		buyBtn.AutoButtonColor = canBuy
		buyBtn.Font = Enum.Font.GothamBold
		if not hasFreeInc then
			buyBtn.Text = "Couveuse occupée (éclore un œuf d'abord)"
		elseif freeNow then
			buyBtn.Text = "Obtenir Gratuitement (Filet de sécurité)"
		else
			local ceilStr = BigInt.formatCompactCeil(costBi)
			local exactStr = BigInt.formatExact(costBi)
			buyBtn.Text = if canAfford
				then string.format("Acheter — %s pièces (%s)", ceilStr, exactStr)
				else string.format("Solde requis : %s pièces (%s)", ceilStr, exactStr)
		end
		buyBtn.TextColor3 = if canBuy then Color3.new(1, 1, 1) else hex("#94A3B8")
		buyBtn.TextScaled = true
		buyBtn.ZIndex = 24
		buyBtn.Parent = card
		addCorner(buyBtn, 8)
		local bc = Instance.new("UITextSizeConstraint")
		bc.MinTextSize = 10
		bc.MaxTextSize = 14
		bc.Parent = buyBtn
		buyBtn.MouseButton1Click:Connect(function()
			if canBuy then
				self.callbacks.onBuyEgg(eggId)
			end
		end)
	end
end

----------------------------------------------------------------------
-- ONGLET 2 : TERRAIN, ÉVOLUTIONS & TECHNOLOGIES POST-Dc
----------------------------------------------------------------------

function ShopPlotUI:_addUpgradeCard(order: number, opts: {
	title: string,
	subtitle: string,
	costStr: string?,
	ownedOrMax: boolean,
	ownedLabel: string?,
	lockedReason: string?,
	accent: Color3,
	upgradeId: string,
})
	local balanceBi = parseBig(self.state.profile.coins)
	local costBi = if opts.costStr then parseBig(opts.costStr) else nil
	local canAfford = (not opts.ownedOrMax) and (opts.lockedReason == nil) and (costBi ~= nil) and BigInt.gte(balanceBi, costBi)

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = hex("#1E293B")
	card.LayoutOrder = order
	card.ZIndex = 23
	card.Parent = self.scroll
	addCorner(card, 10)
	addStroke(card, opts.accent, 1.5, 0.28)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 9)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = card

	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Vertical
	l.Padding = UDim.new(0, 5)
	l.Parent = card

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, 0, 0, 22)
	tLbl.BackgroundTransparency = 1
	tLbl.Font = Enum.Font.GothamBold
	tLbl.Text = opts.title
	tLbl.TextColor3 = opts.accent
	tLbl.TextScaled = true
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.ZIndex = 24
	tLbl.Parent = card
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 11
	tc.MaxTextSize = 15
	tc.Parent = tLbl

	local dLbl = Instance.new("TextLabel")
	dLbl.Size = UDim2.new(1, 0, 0, 0)
	dLbl.AutomaticSize = Enum.AutomaticSize.Y
	dLbl.BackgroundTransparency = 1
	dLbl.Font = Enum.Font.GothamMedium
	dLbl.Text = opts.subtitle
	dLbl.TextColor3 = hex("#CBD5E1")
	dLbl.TextSize = 12
	dLbl.TextWrapped = true
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.ZIndex = 24
	dLbl.Parent = card

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 36)
	btn.BackgroundColor3 = if opts.ownedOrMax then hex("#14532D") elseif canAfford then hex("#0EA5E9") else hex("#334155")
	btn.Active = canAfford
	btn.AutoButtonColor = canAfford
	btn.Font = Enum.Font.GothamBold
	if opts.ownedOrMax then
		btn.Text = opts.ownedLabel or "✓ Niveau Maximum atteint"
		btn.TextColor3 = hex("#86EFAC")
	elseif opts.lockedReason then
		btn.Text = "🔒 " .. opts.lockedReason
		btn.TextColor3 = hex("#94A3B8")
	elseif costBi then
		local ceilStr = BigInt.formatCompactCeil(costBi)
		local exactStr = BigInt.formatExact(costBi)
		btn.Text = if canAfford
			then string.format("Améliorer — %s pièces (%s)", ceilStr, exactStr)
			else string.format("Coût : %s pièces (%s)", ceilStr, exactStr)
		btn.TextColor3 = if canAfford then Color3.new(1, 1, 1) else hex("#94A3B8")
	end
	btn.TextScaled = true
	btn.ZIndex = 24
	btn.Parent = card
	addCorner(btn, 8)
	local bc = Instance.new("UITextSizeConstraint")
	bc.MinTextSize = 10
	bc.MaxTextSize = 13
	bc.Parent = btn

	btn.MouseButton1Click:Connect(function()
		if canAfford then
			self.callbacks.onBuyUpgrade(opts.upgradeId)
		end
	end)
end

function ShopPlotUI:_renderUpgradesTab()
	local up = self.state.profile.upgrades or {}
	local nextCosts = self.state.nextUpgradeCosts or {}

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- 1. Emplacements de terrain (4 -> 12)
	local curSlots = tonumber(up.plotSlots) or 4
	local slotCost = nextCosts.plotSlots
	if not slotCost and curSlots < GameConfig.MAX_PLOT_SLOTS then
		for _, r in ipairs(GameConfig.UPGRADES.plotSlots) do
			if r.slotCount == curSlots + 1 then
				slotCost = r.cost
				break
			end
		end
	end
	self:_addUpgradeCard(nextOrder(), {
		title = string.format("🏡 Emplacements de Terrain (%d / %d)", curSlots, GameConfig.MAX_PLOT_SLOTS),
		subtitle = "Débloque un nouveau socle sur votre terrain pour placer plus de monstres et diversifier vos espèces.",
		costStr = slotCost,
		ownedOrMax = curSlots >= GameConfig.MAX_PLOT_SLOTS,
		accent = hex("#4FBF67"),
		upgradeId = "plotSlots",
	})

	-- 2. Couveuse (1 -> 15)
	local curInc = tonumber(up.incubatorLevel) or 1
	local curIncRow = GameConfig.UPGRADES.incubatorLevel[curInc]
	local nextIncRow = GameConfig.UPGRADES.incubatorLevel[curInc + 1]
	self:_addUpgradeCard(nextOrder(), {
		title = string.format("🥚 Niveau de Couveuse (%d / %d)", curInc, #GameConfig.UPGRADES.incubatorLevel),
		subtitle = string.format(
			"Actuel : +%d %% vitesse d'éclosion • Bonus mutations communes +%.1f %% / rares +%.2f %% / Néant +%.2f %%.",
			curIncRow and curIncRow.speedBonusPct or 0,
			(curIncRow and curIncRow.commonMutBonusBps or 0) / 100,
			(curIncRow and curIncRow.rareMutBonusBps or 0) / 100,
			(curIncRow and curIncRow.voidMutBonusBps or 0) / 100
		),
		costStr = nextCosts.incubatorLevel or (nextIncRow and nextIncRow.cost),
		ownedOrMax = nextIncRow == nil,
		accent = hex("#FFAA33"),
		upgradeId = "incubatorLevel",
	})

	-- 3. Amplificateur de Lignée (0 -> 20)
	local curLa = tonumber(up.lineageAmpLevel) or 0
	local curLaRow = GameConfig.UPGRADES.lineageAmpLevel[curLa]
	local nextLaRow = GameConfig.UPGRADES.lineageAmpLevel[curLa + 1]
	self:_addUpgradeCard(nextOrder(), {
		title = string.format("📖 Amplificateur de Lignée (%d / 20)", curLa),
		subtitle = string.format(
			"Multiplie vos revenus selon le nombre d'espèces dans votre Carnet et la variété sur votre terrain (Actuel : %s%s).",
			if curLaRow then formatMult(curLaRow.baseMultNum, curLaRow.baseMultDen) else "x1",
			if nextLaRow then (" → Suivant : " .. formatMult(nextLaRow.baseMultNum, nextLaRow.baseMultDen)) else ""
		),
		costStr = nextCosts.lineageAmpLevel or (nextLaRow and nextLaRow.cost),
		ownedOrMax = nextLaRow == nil,
		accent = hex("#3AD6FF"),
		upgradeId = "lineageAmpLevel",
	})

	-- 4. Résonance de Terrain (0 -> 50, jusqu'à Vg+)
	local curRes = tonumber(up.resonanceLevel) or 0
	local curResRow = GameConfig.UPGRADES.resonanceLevel[curRes]
	local nextResRow = GameConfig.UPGRADES.resonanceLevel[curRes + 1]
	self:_addUpgradeCard(nextOrder(), {
		title = string.format("⚡ Résonance de Terrain (%d / 50)", curRes),
		subtitle = string.format(
			"Multiplicateur global de votre terrain jusqu'aux paliers Dc, Vg et 1e66+ (Actuel : %s%s).",
			if curResRow then formatMult(curResRow.multNum, curResRow.multDen) else "x1",
			if nextResRow then (" → Suivant : " .. formatMult(nextResRow.multNum, nextResRow.multDen)) else ""
		),
		costStr = nextCosts.resonanceLevel or (nextResRow and nextResRow.cost),
		ownedOrMax = nextResRow == nil,
		accent = hex("#F5C542"),
		upgradeId = "resonanceLevel",
	})

	-- Section dédiée : Technologies Post-Dc
	local postHeader = Instance.new("TextLabel")
	postHeader.Size = UDim2.new(1, 0, 0, 26)
	postHeader.BackgroundColor3 = hex("#2A194A")
	postHeader.Font = Enum.Font.GothamBold
	postHeader.Text = "✨ Technologies Post-Dc (≥ 1 Dc = 10³³) — Nouvelles mécaniques"
	postHeader.TextColor3 = hex("#D8B4FE")
	postHeader.TextScaled = true
	postHeader.LayoutOrder = nextOrder()
	postHeader.ZIndex = 23
	postHeader.Parent = self.scroll
	addCorner(postHeader, 8)
	local phc = Instance.new("UITextSizeConstraint")
	phc.MinTextSize = 10
	phc.MaxTextSize = 14
	phc.Parent = postHeader

	-- Post-Dc #1 : Seconde Zone de Mutation (1 Dc)
	local dmz = GameConfig.UPGRADES.dualMutationZone
	self:_addUpgradeCard(nextOrder(), {
		title = "🔮 " .. dmz.nameFr .. " (Post-Dc #1)",
		subtitle = "Débloque la Couveuse Zone 2 (+2.5 % Galaxie, +1.5 % Néant) + Résonance Croisée x10 (jusqu'à x60 avec Galaxie+Néant) sur toute créature à ≥ 2 mutations.",
		costStr = dmz.unlockCost,
		ownedOrMax = up.dualMutationZone == true,
		ownedLabel = "✓ Zone de Double Mutation active",
		accent = hex("#A66BFF"),
		upgradeId = "dualMutationZone",
	})

	-- Post-Dc #2 : Stabilisateur Génétique (100 Dc) + Tiers (1..6)
	local ts = GameConfig.UPGRADES.traitStabilizer
	if up.traitStabilizer ~= true then
		self:_addUpgradeCard(nextOrder(), {
			title = "🧬 " .. ts.nameFr .. " (Post-Dc #2)",
			subtitle = "Permet de verrouiller à 100 % un trait hérité (mutation ou Titanesque) au Laboratoire et octroie x25 aux lignées stabilisées (G2+ avec ≥ 2 mutations ou Titanesque).",
			costStr = ts.unlockCost,
			ownedOrMax = false,
			accent = hex("#C084FC"),
			upgradeId = "traitStabilizer",
		})
	else
		local curTier = math.max(1, tonumber(up.stabilizerTier) or 1)
		local curTRow = ts.tiers[curTier]
		local nextTRow = ts.tiers[curTier + 1]
		self:_addUpgradeCard(nextOrder(), {
			title = string.format("🧬 Stabilisateur de Traits — Palier %d / %d", curTier, #ts.tiers),
			subtitle = string.format(
				"Bonus lignée stabilisée : %s%s • Frais de fusion réduits (%d s de revenu).",
				if curTRow then formatMult(curTRow.lineageMultNum, curTRow.lineageMultDen) else "x25",
				if nextTRow then (" → Suivant : " .. formatMult(nextTRow.lineageMultNum, nextTRow.lineageMultDen)) else "",
				if curTRow then curTRow.fusionFeeSecondsOfIncome else 30
			),
			costStr = nextCosts.stabilizerTier or (nextTRow and nextTRow.cost),
			ownedOrMax = nextTRow == nil,
			ownedLabel = "✓ Stabilisateur Palier Max (x8 000)",
			accent = hex("#C084FC"),
			upgradeId = "stabilizerTier",
		})
	end

	-- Post-Dc #3 : Couveuse Bi-Climat (1 Td)
	local dci = GameConfig.UPGRADES.dualClimateIncubator
	self:_addUpgradeCard(nextOrder(), {
		title = "🌌 " .. dci.nameFr .. " (Post-Dc #3)",
		subtitle = "Débloque la Tempête Boréale sur votre Balise Météo (Orage + Blizzard + Néant 5 %), booste les Hybrides T2 (x40 à x80) et porte l'Arc Conducteur global à x3 (Orage) / x5 (Boréale) !",
		costStr = dci.unlockCost,
		ownedOrMax = up.dualClimateIncubator == true,
		ownedLabel = "✓ Incubateur Bi-Climat actif",
		accent = hex("#818CF8"),
		upgradeId = "dualClimateIncubator",
	})
end

----------------------------------------------------------------------
-- ONGLET 3 : MÉTÉO & BALISE LOCALE + MOMENT SIGNATURE ARC CONDUCTEUR
----------------------------------------------------------------------

function ShopPlotUI:_renderWeatherTab()
	local profile = self.state.profile
	local balanceBi = parseBig(profile.coins)
	local nowSec = tonumber(self.state.serverTime) or os.time()
	local effW = tostring(self.state.effectiveWeather or self.state.weather or "clear")
	local globW = tostring(self.state.globalWeather or "clear")
	local globRem = math.max(0, math.floor(tonumber(self.state.globalWeatherRemaining) or 0))
	local locRem = math.max(0, math.floor(tonumber(self.state.localWeatherRemaining) or 0))
	local cdUntil = tonumber(profile.weatherBeaconCooldownUntil) or 0
	local cdRem = math.max(0, cdUntil - nowSec)
	local arcActive = self.state.myArcActive == true

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local effDef = GameConfig.WEATHER[effW] or GameConfig.WEATHER.clear
	local globDef = GameConfig.WEATHER[globW] or GameConfig.WEATHER.clear

	-- Statut météo actuel
	local statusCard = Instance.new("Frame")
	statusCard.Size = UDim2.new(1, 0, 0, 0)
	statusCard.AutomaticSize = Enum.AutomaticSize.Y
	statusCard.BackgroundColor3 = hex("#1E293B")
	statusCard.LayoutOrder = nextOrder()
	statusCard.ZIndex = 23
	statusCard.Parent = self.scroll
	addCorner(statusCard, 10)
	addStroke(statusCard, hex(effDef.colorHex), 1.8, 0.2)

	local sp = Instance.new("UIPadding")
	sp.PaddingLeft = UDim.new(0, 12)
	sp.PaddingRight = UDim.new(0, 12)
	sp.PaddingTop = UDim.new(0, 10)
	sp.PaddingBottom = UDim.new(0, 10)
	sp.Parent = statusCard

	local statusText = Instance.new("TextLabel")
	statusText.Size = UDim2.new(1, 0, 0, 0)
	statusText.AutomaticSize = Enum.AutomaticSize.Y
	statusText.BackgroundTransparency = 1
	statusText.Font = Enum.Font.GothamSemibold
	statusText.Text = string.format(
		"Météo sur votre terrain : %s%s\n%s\nMétéo globale serveur : %s (prochain changement dans %d s)",
		effDef.nameFr,
		if locRem > 0 then (" (Balise locale : " .. tostring(locRem) .. " s)") else " (Cycle naturel)",
		effDef.description,
		globDef.nameFr,
		globRem
	)
	statusText.TextColor3 = hex("#F8FAFC")
	statusText.TextSize = 13
	statusText.TextWrapped = true
	statusText.TextXAlignment = Enum.TextXAlignment.Left
	statusText.ZIndex = 24
	statusText.Parent = statusCard

	-- Encart explicatif Moment Signature : Arc Conducteur (5 % -> 50 %)
	local arcCard = Instance.new("Frame")
	arcCard.Size = UDim2.new(1, 0, 0, 0)
	arcCard.AutomaticSize = Enum.AutomaticSize.Y
	arcCard.BackgroundColor3 = if arcActive then hex("#2D250D") else hex("#172033")
	arcCard.LayoutOrder = nextOrder()
	arcCard.ZIndex = 23
	arcCard.Parent = self.scroll
	addCorner(arcCard, 10)
	addStroke(arcCard, hex("#FFE14D"), if arcActive then 2.2 else 1.4, 0.15)

	local ap = Instance.new("UIPadding")
	ap.PaddingLeft = UDim.new(0, 12)
	ap.PaddingRight = UDim.new(0, 12)
	ap.PaddingTop = UDim.new(0, 10)
	ap.PaddingBottom = UDim.new(0, 10)
	ap.Parent = arcCard

	local arcText = Instance.new("TextLabel")
	arcText.Size = UDim2.new(1, 0, 0, 0)
	arcText.AutomaticSize = Enum.AutomaticSize.Y
	arcText.BackgroundTransparency = 1
	arcText.Font = Enum.Font.GothamMedium
	arcText.Text = (if arcActive
		then "⚡ ARC CONDUCTEUR ACTIF SUR VOTRE TERRAIN !\n"
		else "⚡ Synergie Signature — L'Arc Conducteur :\n")
		.. "1. Placez 2 monstres conducteurs (Voltine ⚡, Ferroc ⚡, Foudroche ⚡ ou Pyrotonnerre ⚡) à ≤ 18 studs (+4 studs si un conducteur est Titanesque) autour de votre couveuse (ex. Emplacements #1 et #2).\n"
		.. "2. Attendez un Orage naturel ou déclenchez un Micro-Orage via votre Balise Météo.\n"
		.. "3. Effet exact : la chance de mutation Électrique passe de 5 % (Calme) → 15 % (Orage) → 50 % sous Arc Conducteur !"
	arcText.TextColor3 = if arcActive then hex("#FFE14D") else hex("#E2E8F0")
	arcText.TextSize = 12
	arcText.TextWrapped = true
	arcText.TextXAlignment = Enum.TextXAlignment.Left
	arcText.ZIndex = 24
	arcText.Parent = arcCard

	-- Déclencheurs de la Balise Météo locale
	local bHeader = Instance.new("TextLabel")
	bHeader.Size = UDim2.new(1, 0, 0, 22)
	bHeader.BackgroundTransparency = 1
	bHeader.Font = Enum.Font.GothamBold
	bHeader.Text = if cdRem > 0
		then string.format("📡 Balise Météo locale (recharge : %d s)", cdRem)
		else "📡 Balise Météo locale (prête — n'affecte que votre terrain) :"
	bHeader.TextColor3 = hex("#7DD3FC")
	bHeader.TextSize = 13
	bHeader.TextXAlignment = Enum.TextXAlignment.Left
	bHeader.LayoutOrder = nextOrder()
	bHeader.ZIndex = 23
	bHeader.Parent = self.scroll

	local triggersOrder = {
		{ id = "storm", title = "⛈ Micro-Orage local", desc = "Active l'Orage sur votre terrain (120 s). Déclenche l'Arc Conducteur -> Électrique 50 % !" },
		{ id = "blizzard", title = "❄ Micro-Blizzard local", desc = "Active le Blizzard sur votre terrain (120 s) : Givré 30 %, Galaxie 5 %." },
		{ id = "boreal", title = "🌌 Tempête Boréale (Bi-Climat)", desc = "Post-Dc : combine Orage + Arc Conducteur + Blizzard + Néant 5 % pendant 180 s !" },
	}

	local dualClimateOwned = profile.upgrades and profile.upgrades.dualClimateIncubator == true

	for _, t in ipairs(triggersOrder) do
		local cfg = GameConfig.UPGRADES.weatherBeacon.triggers[t.id]
		local wDef = GameConfig.WEATHER[t.id]
		local costBi = parseBig(cfg.cost)
		local requiresBi = cfg.requiresUpgrade == "dualClimateIncubator"
		local unlocked = (not requiresBi) or dualClimateOwned
		local canAfford = BigInt.gte(balanceBi, costBi)
		local canTrigger = unlocked and canAfford and (cdRem <= 0)

		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = hex("#1E293B")
		card.LayoutOrder = nextOrder()
		card.ZIndex = 23
		card.Parent = self.scroll
		addCorner(card, 10)
		addStroke(card, hex(wDef.colorHex), 1.5, 0.25)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.PaddingTop = UDim.new(0, 9)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.Parent = card

		local l = Instance.new("UIListLayout")
		l.FillDirection = Enum.FillDirection.Vertical
		l.Padding = UDim.new(0, 5)
		l.Parent = card

		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.new(1, 0, 0, 20)
		tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.GothamBold
		tl.Text = t.title
		tl.TextColor3 = hex(wDef.colorHex)
		tl.TextSize = 14
		tl.TextXAlignment = Enum.TextXAlignment.Left
		tl.ZIndex = 24
		tl.Parent = card

		local dl = Instance.new("TextLabel")
		dl.Size = UDim2.new(1, 0, 0, 0)
		dl.AutomaticSize = Enum.AutomaticSize.Y
		dl.BackgroundTransparency = 1
		dl.Font = Enum.Font.GothamMedium
		dl.Text = t.desc
		dl.TextColor3 = hex("#CBD5E1")
		dl.TextSize = 12
		dl.TextWrapped = true
		dl.TextXAlignment = Enum.TextXAlignment.Left
		dl.ZIndex = 24
		dl.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, 36)
		btn.BackgroundColor3 = if canTrigger then hex("#0EA5E9") else hex("#334155")
		btn.Active = canTrigger
		btn.AutoButtonColor = canTrigger
		btn.Font = Enum.Font.GothamBold
		if not unlocked then
			btn.Text = "🔒 Requiert l'Incubateur Bi-Climat (onglet Terrain, 1 Td)"
		elseif cdRem > 0 then
			btn.Text = string.format("Recharge Balise : %d s restantes", cdRem)
		else
			btn.Text = string.format("Déclencher — %s pièces", BigInt.formatCompactCeil(costBi))
		end
		btn.TextColor3 = if canTrigger then Color3.new(1, 1, 1) else hex("#94A3B8")
		btn.TextScaled = true
		btn.ZIndex = 24
		btn.Parent = card
		addCorner(btn, 8)
		local bc = Instance.new("UITextSizeConstraint")
		bc.MinTextSize = 10
		bc.MaxTextSize = 13
		bc.Parent = btn

		btn.MouseButton1Click:Connect(function()
			if canTrigger then
				self.callbacks.onActivateBeacon(t.id)
			end
		end)
	end
end

----------------------------------------------------------------------
-- ONGLET 4 : LÉGENDE DES NOMBRES (K -> Vg -> 1e66+)
----------------------------------------------------------------------

function ShopPlotUI:_renderLegendTab()
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, 0, 0, 0)
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.BackgroundColor3 = hex("#1E293B")
	info.Font = Enum.Font.GothamMedium
	info.Text = "🔢 Échelle courte des grands nombres de MixAMonster\n• Votre solde et vos revenus sont tronqués vers le bas (jamais surestimés).\n• Les coûts sont arrondis vers le haut : si votre solde affiché dépasse le coût, l'achat est garanti.\n• Cliquez sur votre solde en haut de l'écran pour afficher sa valeur exacte."
	info.TextColor3 = hex("#E2E8F0")
	info.TextSize = 12
	info.TextWrapped = true
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.LayoutOrder = nextOrder()
	info.ZIndex = 23
	info.Parent = self.scroll
	addCorner(info, 10)
	local ip = Instance.new("UIPadding")
	ip.PaddingLeft = UDim.new(0, 10)
	ip.PaddingRight = UDim.new(0, 10)
	ip.PaddingTop = UDim.new(0, 8)
	ip.PaddingBottom = UDim.new(0, 8)
	ip.Parent = info

	local grid = Instance.new("Frame")
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.BackgroundTransparency = 1
	grid.LayoutOrder = nextOrder()
	grid.ZIndex = 23
	grid.Parent = self.scroll

	local gL = Instance.new("UIGridLayout")
	gL.CellSize = UDim2.new(0.5, -5, 0, 32)
	gL.CellPadding = UDim2.new(0, 6, 0, 6)
	gL.SortOrder = Enum.SortOrder.LayoutOrder
	gL.Parent = grid

	for idx, entry in ipairs(BigInt.SUFFIX_TABLE) do
		local highlight = (entry.suffix == "Dc" or entry.suffix == "Td" or entry.suffix == "Vg")
		local row = Instance.new("TextLabel")
		row.LayoutOrder = idx
		row.BackgroundColor3 = if highlight then hex("#2A194A") else hex("#1E293B")
		row.Font = Enum.Font.GothamBold
		row.Text = string.format("  %s  =  10^%d  (%s)", entry.suffix, entry.power, entry.nameFr)
		row.TextColor3 = if highlight then hex("#FDE68A") else hex("#E2E8F0")
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.ZIndex = 24
		row.Parent = grid
		addCorner(row, 7)
		local rc = Instance.new("UITextSizeConstraint")
		rc.MinTextSize = 9
		rc.MaxTextSize = 12
		rc.Parent = row
	end

	local sciCard = Instance.new("TextLabel")
	sciCard.Size = UDim2.new(1, 0, 0, 38)
	sciCard.BackgroundColor3 = hex("#1E3A5F")
	sciCard.Font = Enum.Font.GothamBold
	sciCard.Text = "🚀 Dès 10^66 : notation scientifique normalisée à 3 chiffres (ex. 1e66, 2.45e72, 9.99e99)"
	sciCard.TextColor3 = hex("#7DD3FC")
	sciCard.TextScaled = true
	sciCard.LayoutOrder = nextOrder()
	sciCard.ZIndex = 23
	sciCard.Parent = self.scroll
	addCorner(sciCard, 8)
	local sc = Instance.new("UITextSizeConstraint")
	sc.MinTextSize = 10
	sc.MaxTextSize = 13
	sc.Parent = sciCard
end

return ShopPlotUI
