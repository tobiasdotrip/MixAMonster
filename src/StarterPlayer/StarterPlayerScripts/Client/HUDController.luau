--!strict
--[[
	HUDController.luau
	Barre supérieure responsive (mobile/PC), affichage BigInt compact + exact au clic/survol,
	météo & arc conducteur, bandeau d'objectif discret, barre d'accès rapide,
	panneau Paramètres, toasts d'annonces (respecte muteAnnouncements) et modale Hors Ligne.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))

local HUDController = {}
HUDController.__index = HUDController

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local WEATHER_ICONS: { [string]: string } = {
	clear = "☀",
	storm = "⛈",
	blizzard = "❄",
	boreal = "🌌",
}

local function parseBig(val: any): any
	if type(val) == "table" and val.limbs then
		return val
	elseif type(val) == "string" then
		local p = BigInt.tryParse(val)
		if p then
			return p
		end
	elseif type(val) == "number" and val >= 0 then
		return BigInt.fromNumber(math.floor(val))
	end
	return BigInt.zero()
end

local function formatDurationFr(sec: number): string
	local s = math.max(0, math.floor(sec))
	if s < 60 then
		return tostring(s) .. " s"
	end
	local m = math.floor(s / 60)
	local remS = s % 60
	if m < 60 then
		return if remS > 0 then string.format("%d min %02d s", m, remS) else string.format("%d min", m)
	end
	local h = math.floor(m / 60)
	local remM = m % 60
	return string.format("%d h %02d min", h, remM)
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

function HUDController.new(screenGui: ScreenGui, callbacks: {
	onQuickHatch: () -> (),
	onOpenLab: () -> (),
	onOpenInventoryDex: (tabName: string?) -> (),
	onOpenShop: (tabName: string?) -> (),
	onOpenWeather: () -> (),
	onUpdateSetting: (key: string, value: boolean) -> (),
	onOpenLegend: () -> (),
})
	local self = setmetatable({}, HUDController)
	self.gui = screenGui
	self.callbacks = callbacks
	self.exactOpen = false
	self.settingsOpen = false
	self.lastState = nil :: any
	self.toastCounter = 0

	self:_buildTopBar()
	self:_buildObjectiveBanner()
	self:_buildBottomNav()
	self:_buildExactPopover()
	self:_buildSettingsPanel()
	self:_buildToastContainer()
	self:_buildOfflineModal()

	return self
end

function HUDController:_buildTopBar()
	local topBar = Instance.new("Frame")
	topBar.Name = "TopHUD"
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Position = UDim2.new(0.5, 0, 0, 8)
	topBar.Size = UDim2.new(0.96, 0, 0, 48)
	topBar.BackgroundColor3 = hex("#141B2D")
	topBar.BackgroundTransparency = 0.08
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 10
	topBar.Parent = self.gui
	addCorner(topBar, 12)
	addStroke(topBar, hex("#334155"), 1.5, 0.2)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(760, 52)
	sc.MinSize = Vector2.new(300, 44)
	sc.Parent = topBar

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = topBar

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = topBar

	-- Bouton Solde (clic ou survol affiche la valeur exacte)
	local balanceBtn = Instance.new("TextButton")
	balanceBtn.Name = "BalanceBtn"
	balanceBtn.Size = UDim2.new(0.36, -4, 1, 0)
	balanceBtn.BackgroundColor3 = hex("#1E293B")
	balanceBtn.AutoButtonColor = true
	balanceBtn.Font = Enum.Font.GothamBold
	balanceBtn.Text = "💰 0"
	balanceBtn.TextColor3 = hex("#FDE68A")
	balanceBtn.TextScaled = true
	balanceBtn.ZIndex = 11
	balanceBtn.Parent = topBar
	addCorner(balanceBtn, 8)
	addStroke(balanceBtn, hex("#F5C542"), 1.2, 0.45)

	local bConstraint = Instance.new("UITextSizeConstraint")
	bConstraint.MinTextSize = 10
	bConstraint.MaxTextSize = 18
	bConstraint.Parent = balanceBtn

	balanceBtn.MouseButton1Click:Connect(function()
		self.exactOpen = not self.exactOpen
		self.exactPopover.Visible = self.exactOpen
	end)
	balanceBtn.MouseEnter:Connect(function()
		self.exactPopover.Visible = true
	end)
	balanceBtn.MouseLeave:Connect(function()
		if not self.exactOpen then
			self.exactPopover.Visible = false
		end
	end)

	-- Badge Revenu/s
	local incomeFrame = Instance.new("TextButton")
	incomeFrame.Name = "IncomeBtn"
	incomeFrame.Size = UDim2.new(0.28, -4, 1, 0)
	incomeFrame.BackgroundColor3 = hex("#1E293B")
	incomeFrame.AutoButtonColor = true
	incomeFrame.Font = Enum.Font.GothamSemibold
	incomeFrame.Text = "+0/s"
	incomeFrame.TextColor3 = hex("#6EE7B7")
	incomeFrame.TextScaled = true
	incomeFrame.ZIndex = 11
	incomeFrame.Parent = topBar
	addCorner(incomeFrame, 8)
	addStroke(incomeFrame, hex("#334155"), 1, 0.35)

	local iConstraint = Instance.new("UITextSizeConstraint")
	iConstraint.MinTextSize = 10
	iConstraint.MaxTextSize = 16
	iConstraint.Parent = incomeFrame

	incomeFrame.MouseButton1Click:Connect(function()
		self.exactOpen = not self.exactOpen
		self.exactPopover.Visible = self.exactOpen
	end)

	-- Badge Météo (+ indicateur Arc)
	local weatherBtn = Instance.new("TextButton")
	weatherBtn.Name = "WeatherBtn"
	weatherBtn.Size = UDim2.new(0.36, -4, 1, 0)
	weatherBtn.BackgroundColor3 = hex("#1E293B")
	weatherBtn.AutoButtonColor = true
	weatherBtn.Font = Enum.Font.GothamBold
	weatherBtn.Text = "☀ Calme"
	weatherBtn.TextColor3 = hex("#87CEEB")
	weatherBtn.TextScaled = true
	weatherBtn.ZIndex = 11
	weatherBtn.Parent = topBar
	addCorner(weatherBtn, 8)
	self.weatherStroke = addStroke(weatherBtn, hex("#87CEEB"), 1.4, 0.35)

	local wConstraint = Instance.new("UITextSizeConstraint")
	wConstraint.MinTextSize = 10
	wConstraint.MaxTextSize = 15
	wConstraint.Parent = weatherBtn

	weatherBtn.MouseButton1Click:Connect(function()
		self.callbacks.onOpenWeather()
	end)

	self.topBar = topBar
	self.balanceBtn = balanceBtn
	self.incomeBtn = incomeFrame
	self.weatherBtn = weatherBtn
end

function HUDController:_buildExactPopover()
	local pop = Instance.new("Frame")
	pop.Name = "ExactValuePopover"
	pop.AnchorPoint = Vector2.new(0.5, 0)
	pop.Position = UDim2.new(0.5, 0, 0, 62)
	pop.Size = UDim2.new(0.92, 0, 0, 74)
	pop.BackgroundColor3 = hex("#0F172A")
	pop.BackgroundTransparency = 0.04
	pop.Visible = false
	pop.ZIndex = 25
	pop.Parent = self.gui
	addCorner(pop, 10)
	addStroke(pop, hex("#F5C542"), 1.5, 0.25)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(520, 90)
	sc.Parent = pop

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = pop

	local exactCoins = Instance.new("TextLabel")
	exactCoins.Name = "ExactCoins"
	exactCoins.Size = UDim2.new(1, -28, 0, 26)
	exactCoins.BackgroundTransparency = 1
	exactCoins.Font = Enum.Font.GothamBold
	exactCoins.Text = "Solde exact : 0 pièces"
	exactCoins.TextColor3 = hex("#FDE68A")
	exactCoins.TextScaled = true
	exactCoins.TextXAlignment = Enum.TextXAlignment.Left
	exactCoins.ZIndex = 26
	exactCoins.Parent = pop
	local c1 = Instance.new("UITextSizeConstraint")
	c1.MaxTextSize = 15
	c1.MinTextSize = 10
	c1.Parent = exactCoins

	local exactIncome = Instance.new("TextLabel")
	exactIncome.Name = "ExactIncome"
	exactIncome.Size = UDim2.new(1, -28, 0, 22)
	exactIncome.Position = UDim2.new(0, 0, 0, 28)
	exactIncome.BackgroundTransparency = 1
	exactIncome.Font = Enum.Font.GothamMedium
	exactIncome.Text = "Revenu exact : 0 pièces/s"
	exactIncome.TextColor3 = hex("#6EE7B7")
	exactIncome.TextScaled = true
	exactIncome.TextXAlignment = Enum.TextXAlignment.Left
	exactIncome.ZIndex = 26
	exactIncome.Parent = pop
	local c2 = Instance.new("UITextSizeConstraint")
	c2.MaxTextSize = 13
	c2.MinTextSize = 10
	c2.Parent = exactIncome

	local tip = Instance.new("TextLabel")
	tip.Size = UDim2.new(1, 0, 0, 14)
	tip.Position = UDim2.new(0, 0, 1, -14)
	tip.BackgroundTransparency = 1
	tip.Font = Enum.Font.Gotham
	tip.Text = "Solde tronqué vers le bas • Coûts arrondis vers le haut (aucun faux positif)"
	tip.TextColor3 = hex("#94A3B8")
	tip.TextScaled = true
	tip.TextXAlignment = Enum.TextXAlignment.Left
	tip.ZIndex = 26
	tip.Parent = pop

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(24, 24)
	closeBtn.Position = UDim2.new(1, -24, 0, 0)
	closeBtn.BackgroundColor3 = hex("#334155")
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 13
	closeBtn.ZIndex = 27
	closeBtn.Parent = pop
	addCorner(closeBtn, 6)
	closeBtn.MouseButton1Click:Connect(function()
		self.exactOpen = false
		pop.Visible = false
	end)

	self.exactPopover = pop
	self.exactCoinsLabel = exactCoins
	self.exactIncomeLabel = exactIncome
end

function HUDController:_buildObjectiveBanner()
	local banner = Instance.new("TextButton")
	banner.Name = "ObjectiveBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 60)
	banner.Size = UDim2.new(0.92, 0, 0, 30)
	banner.BackgroundColor3 = hex("#1E293B")
	banner.BackgroundTransparency = 0.14
	banner.AutoButtonColor = true
	banner.Font = Enum.Font.GothamMedium
	banner.Text = "✨ Bienvenue sur MixAMonster !"
	banner.TextColor3 = hex("#E2E8F0")
	banner.TextScaled = true
	banner.ZIndex = 9
	banner.Parent = self.gui
	addCorner(banner, 8)
	self.bannerStroke = addStroke(banner, hex("#3AD6FF"), 1.2, 0.35)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(680, 34)
	sc.MinSize = Vector2.new(280, 26)
	sc.Parent = banner

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = banner

	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 10
	tc.MaxTextSize = 14
	tc.Parent = banner

	banner.MouseButton1Click:Connect(function()
		local st = self.lastState
		if not st then
			return
		end
		local step = st.profile and st.profile.tutorial and st.profile.tutorial.step or 3
		if step == 0 or step == 1 then
			self.callbacks.onQuickHatch()
		elseif step == 2 then
			self.callbacks.onOpenLab()
		else
			-- Si terrain vide mais créatures en inventaire -> Inventaire, sinon Carnet
			local creatures = st.profile and st.profile.creatures or {}
			local placedCount = 0
			for _, c in ipairs(creatures) do
				if c.slotIndex ~= nil then
					placedCount += 1
				end
			end
			if placedCount == 0 and #creatures > 0 then
				self.callbacks.onOpenInventoryDex("inventory")
			else
				self.callbacks.onOpenInventoryDex("codex")
			end
		end
	end)

	self.objectiveBanner = banner
end

function HUDController:_buildBottomNav()
	local bar = Instance.new("Frame")
	bar.Name = "QuickNavBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -10)
	bar.Size = UDim2.new(0.96, 0, 0, 50)
	bar.BackgroundColor3 = hex("#141B2D")
	bar.BackgroundTransparency = 0.08
	bar.BorderSizePixel = 0
	bar.ZIndex = 10
	bar.Parent = self.gui
	addCorner(bar, 14)
	addStroke(bar, hex("#334155"), 1.5, 0.2)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(680, 54)
	sc.MinSize = Vector2.new(300, 46)
	sc.Parent = bar

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = bar

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.Parent = bar

	local items = {
		{ id = "hatch", label = "🥚 Éclore", accent = hex("#FFAA33"), w = 0.185 },
		{ id = "lab", label = "🧪 Labo", accent = hex("#3AD6FF"), w = 0.17 },
		{ id = "dex", label = "🎒 Carnet", accent = hex("#A66BFF"), w = 0.185 },
		{ id = "shop", label = "🛒 Boutique", accent = hex("#4FBF67"), w = 0.195 },
		{ id = "neighbors", label = "🏡 Voisins", accent = hex("#6FD8FF"), w = 0.175 },
		{ id = "settings", label = "⚙", accent = hex("#94A3B8"), w = 0.09 },
	}

	self.navButtons = {} :: { [string]: TextButton }
	self.navStrokes = {} :: { [string]: UIStroke }

	for _, item in ipairs(items) do
		local btn = Instance.new("TextButton")
		btn.Name = "Nav_" .. item.id
		btn.Size = UDim2.new(item.w, -4, 1, 0)
		btn.BackgroundColor3 = hex("#1E293B")
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = item.label
		btn.TextColor3 = hex("#F8FAFC")
		btn.TextScaled = true
		btn.ZIndex = 11
		btn.Parent = bar
		addCorner(btn, 9)
		local st = addStroke(btn, item.accent, 1.3, 0.35)

		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize = 9
		tc.MaxTextSize = 14
		tc.Parent = btn

		btn.MouseButton1Click:Connect(function()
			if item.id == "hatch" then
				self.callbacks.onQuickHatch()
			elseif item.id == "lab" then
				self.callbacks.onOpenLab()
			elseif item.id == "dex" then
				self.callbacks.onOpenInventoryDex("inventory")
			elseif item.id == "shop" then
				self.callbacks.onOpenShop("eggs")
			elseif item.id == "neighbors" then
				self.callbacks.onOpenInventoryDex("neighbors")
			elseif item.id == "settings" then
				self:toggleSettings()
			end
		end)

		self.navButtons[item.id] = btn
		self.navStrokes[item.id] = st
	end

	-- Pastille d'œuf prêt sur le bouton Éclore
	local badge = Instance.new("TextLabel")
	badge.Name = "ReadyBadge"
	badge.Size = UDim2.fromOffset(20, 20)
	badge.Position = UDim2.new(1, -16, 0, -6)
	badge.BackgroundColor3 = hex("#EF4444")
	badge.Font = Enum.Font.GothamBold
	badge.Text = "1"
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.TextSize = 12
	badge.Visible = false
	badge.ZIndex = 14
	badge.Parent = self.navButtons.hatch
	addCorner(badge, 10)
	self.hatchBadge = badge
end

function HUDController:_buildSettingsPanel()
	local panel = Instance.new("Frame")
	panel.Name = "SettingsPanel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(0.98, 0, 1, -68)
	panel.Size = UDim2.new(0.9, 0, 0, 232)
	panel.BackgroundColor3 = hex("#141B2D")
	panel.BackgroundTransparency = 0.04
	panel.Visible = false
	panel.ZIndex = 30
	panel.Parent = self.gui
	addCorner(panel, 12)
	addStroke(panel, hex("#475569"), 1.6, 0.1)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(310, 250)
	sc.MinSize = Vector2.new(250, 220)
	sc.Parent = panel

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = panel

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, -32, 0, 26)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.GothamBold
	header.Text = "⚙ Paramètres de confort"
	header.TextColor3 = hex("#F8FAFC")
	header.TextSize = 15
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.ZIndex = 31
	header.Parent = panel

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -28, 0, -2)
	closeBtn.BackgroundColor3 = hex("#334155")
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextSize = 14
	closeBtn.ZIndex = 32
	closeBtn.Parent = panel
	addCorner(closeBtn, 7)
	closeBtn.MouseButton1Click:Connect(function()
		self:closeSettings()
	end)

	local toggles = {
		{ key = "muteAnnouncements", label = "Couper les annonces", y = 38 },
		{ key = "fastReveal", label = "Révélation rapide", y = 82 },
		{ key = "reducedMotion", label = "Réduire les animations", y = 126 },
	}
	self.settingButtons = {} :: { [string]: TextButton }

	for _, t in ipairs(toggles) do
		local row = Instance.new("TextButton")
		row.Name = "Toggle_" .. t.key
		row.Size = UDim2.new(1, 0, 0, 38)
		row.Position = UDim2.new(0, 0, 0, t.y)
		row.BackgroundColor3 = hex("#1E293B")
		row.AutoButtonColor = true
		row.Font = Enum.Font.GothamMedium
		row.Text = "  " .. t.label .. " : NON"
		row.TextColor3 = hex("#E2E8F0")
		row.TextSize = 13
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.ZIndex = 31
		row.Parent = panel
		addCorner(row, 8)
		addStroke(row, hex("#334155"), 1, 0.25)

		row.MouseButton1Click:Connect(function()
			local current = false
			if self.lastState and self.lastState.profile and self.lastState.profile.settings then
				current = self.lastState.profile.settings[t.key] == true
			end
			self.callbacks.onUpdateSetting(t.key, not current)
		end)

		self.settingButtons[t.key] = row
	end

	-- Bouton ? Abréviations (K -> Vg -> 1e66)
	local legendBtn = Instance.new("TextButton")
	legendBtn.Name = "LegendBtn"
	legendBtn.Size = UDim2.new(1, 0, 0, 36)
	legendBtn.Position = UDim2.new(0, 0, 0, 174)
	legendBtn.BackgroundColor3 = hex("#0EA5E9")
	legendBtn.AutoButtonColor = true
	legendBtn.Font = Enum.Font.GothamBold
	legendBtn.Text = "? Abréviations (K → Vg → 1e66)"
	legendBtn.TextColor3 = Color3.new(1, 1, 1)
	legendBtn.TextSize = 13
	legendBtn.ZIndex = 31
	legendBtn.Parent = panel
	addCorner(legendBtn, 8)
	legendBtn.MouseButton1Click:Connect(function()
		self:closeSettings()
		self.callbacks.onOpenLegend()
	end)

	self.settingsPanel = panel
end

function HUDController:_buildToastContainer()
	local holder = Instance.new("Frame")
	holder.Name = "ToastContainer"
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 96)
	holder.Size = UDim2.new(0.92, 0, 0, 140)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 20
	holder.Parent = self.gui

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(520, 160)
	sc.Parent = holder

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.Parent = holder

	self.toastContainer = holder
end

function HUDController:_buildOfflineModal()
	local overlay = Instance.new("Frame")
	overlay.Name = "OfflineModalOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.45
	overlay.Visible = false
	overlay.ZIndex = 40
	overlay.Parent = self.gui

	local card = Instance.new("Frame")
	card.Name = "OfflineCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.new(0.9, 0, 0, 260)
	card.BackgroundColor3 = hex("#141B2D")
	card.ZIndex = 41
	card.Parent = overlay
	addCorner(card, 14)
	addStroke(card, hex("#F5C542"), 2, 0.1)

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(420, 280)
	sc.MinSize = Vector2.new(280, 230)
	sc.Parent = card

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 14)
	pad.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 30)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = "🌙 Récompense Hors Ligne"
	title.TextColor3 = hex("#FDE68A")
	title.TextSize = 20
	title.ZIndex = 42
	title.Parent = card

	local body = Instance.new("TextLabel")
	body.Name = "OfflineBody"
	body.Size = UDim2.new(1, 0, 0, 130)
	body.Position = UDim2.new(0, 0, 0, 38)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.GothamMedium
	body.Text = ""
	body.TextColor3 = hex("#E2E8F0")
	body.TextSize = 14
	body.TextWrapped = true
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.ZIndex = 42
	body.Parent = card

	local okBtn = Instance.new("TextButton")
	okBtn.Size = UDim2.new(0.75, 0, 0, 42)
	okBtn.AnchorPoint = Vector2.new(0.5, 1)
	okBtn.Position = UDim2.new(0.5, 0, 1, 0)
	okBtn.BackgroundColor3 = hex("#22C55E")
	okBtn.Font = Enum.Font.GothamBold
	okBtn.Text = "Super, merci !"
	okBtn.TextColor3 = Color3.new(1, 1, 1)
	okBtn.TextSize = 16
	okBtn.ZIndex = 42
	okBtn.Parent = card
	addCorner(okBtn, 10)
	okBtn.MouseButton1Click:Connect(function()
		overlay.Visible = false
	end)

	self.offlineOverlay = overlay
	self.offlineBody = body
end

function HUDController:toggleSettings()
	self.settingsOpen = not self.settingsOpen
	self.settingsPanel.Visible = self.settingsOpen
end

function HUDController:closeSettings()
	self.settingsOpen = false
	self.settingsPanel.Visible = false
end

function HUDController:showToast(message: string, accentColor: Color3?, isAnnouncement: boolean?)
	local st = self.lastState
	local settings = st and st.profile and st.profile.settings or {}
	if isAnnouncement and settings.muteAnnouncements == true then
		return
	end

	self.toastCounter += 1
	local reduced = settings.reducedMotion == true

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast_" .. tostring(self.toastCounter)
	toast.Size = UDim2.new(1, 0, 0, 34)
	toast.BackgroundColor3 = hex("#0F172A")
	toast.BackgroundTransparency = 0.08
	toast.Font = Enum.Font.GothamSemibold
	toast.Text = "  " .. message .. "  "
	toast.TextColor3 = hex("#F8FAFC")
	toast.TextSize = 13
	toast.TextWrapped = true
	toast.ZIndex = 22
	toast.Parent = self.toastContainer
	addCorner(toast, 9)
	addStroke(toast, accentColor or hex("#3AD6FF"), 1.5, 0.2)

	task.delay(3.8, function()
		if not toast.Parent then
			return
		end
		if reduced then
			toast:Destroy()
		else
			local tw = TweenService:Create(toast, TweenInfo.new(0.35), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			})
			tw:Play()
			tw.Completed:Connect(function()
				if toast.Parent then
					toast:Destroy()
				end
			end)
		end
	end)
end

function HUDController:showOfflineReward(payload: { [string]: any })
	local coinsBi = parseBig(payload.coinsAwarded or payload.coins or payload.coinsEarned or payload.amount or "0")
	if BigInt.isZero(coinsBi) then
		return
	end
	local elapsed = tonumber(payload.elapsedSeconds or payload.cappedSeconds or payload.seconds) or 0
	local capped = tonumber(payload.cappedSeconds) or math.min(elapsed, GameConfig.OFFLINE_CAP_SECONDS)
	local compact = BigInt.formatCompactFloor(coinsBi)
	local exact = BigInt.formatExact(coinsBi)

	self.offlineBody.Text = string.format(
		"Vos monstres ont travaillé calmement pendant votre absence (%s, plafonné à 4 h à 50 %% — aucune pénalité).\n\nGain crédité :\n+%s pièces\n(%s pièces exactes)",
		formatDurationFr(capped),
		compact,
		exact
	)
	self.offlineOverlay.Visible = true
end

function HUDController:update(state: { [string]: any })
	self.lastState = state
	local profile = state.profile
	if not profile then
		return
	end

	-- Solde et revenu (truncation floor + exact au clic/survol)
	local coinsBi = parseBig(profile.coins)
	local cpsBi = parseBig(state.coinsPerSec or state.activeCoinsPerSec or "0")

	self.balanceBtn.Text = "💰 " .. BigInt.formatCompactFloor(coinsBi)
	self.incomeBtn.Text = "+" .. BigInt.formatCompactFloor(cpsBi) .. "/s"
	self.exactCoinsLabel.Text = "Solde exact : " .. BigInt.formatExact(coinsBi) .. " pièces"
	self.exactIncomeLabel.Text = "Revenu exact : +" .. BigInt.formatExact(cpsBi) .. " pièces/s"

	-- Météo effective (locale ou globale) + Arc conducteur
	local weatherId = tostring(state.effectiveWeather or state.plotWeather or state.weather or "clear")
	local wDef = GameConfig.WEATHER[weatherId] or GameConfig.WEATHER.clear
	local wColor = hex(wDef.colorHex)
	local wIcon = WEATHER_ICONS[weatherId] or "☀"
	local arcActive = state.myArcActive == true
	local arcInZone = state.plotArcState ~= nil and state.plotArcState.incubatorInZone == true
	local wText = wIcon .. " " .. wDef.nameFr
	if arcActive and arcInZone then
		wText = "⚡ Arc 50% • " .. wDef.nameFr
	elseif arcActive then
		wText = "⚡ Arc actif • " .. wDef.nameFr
	end
	self.weatherBtn.Text = wText
	self.weatherBtn.TextColor3 = if arcActive then hex("#FFE14D") else wColor
	self.weatherStroke.Color = if arcActive then hex("#FFE14D") else wColor

	-- Badge œufs prêts à éclore (uniquement ceux places dans une couveuse)
	local nowSec = tonumber(state.serverTime) or os.time()
	local readyCount = 0
	for _, egg in ipairs(profile.pendingEggs or {}) do
		if egg.placedInIncubator ~= nil and (tonumber(egg.readyAt) or 0) <= nowSec then
			readyCount += 1
		end
	end
	self.hatchBadge.Visible = readyCount > 0
	self.hatchBadge.Text = tostring(readyCount)

	-- Bandeau d'objectif / prochaine action (non intrusif)
	local tutorialStep = profile.tutorial and profile.tutorial.step or 3
	local creatures = profile.creatures or {}
	local placedCount = 0
	for _, c in ipairs(creatures) do
		if c.slotIndex ~= nil then
			placedCount += 1
		end
	end

	if tutorialStep < 3 then
		local tDef = GameConfig.TUTORIAL_STEPS[tutorialStep]
		self.objectiveBanner.Text = "🎯 " .. (if tDef then tDef.hudHintFr else "Faites éclore vos œufs !")
		self.bannerStroke.Color = if tutorialStep == 2 then hex("#3AD6FF") else hex("#FFAA33")
		-- Met légèrement en valeur le bouton Labo à l'étape 2
		self.navStrokes.lab.Thickness = if tutorialStep == 2 then 2.6 else 1.3
		self.navStrokes.hatch.Thickness = if (tutorialStep == 0 or tutorialStep == 1) then 2.6 else 1.3
	else
		self.navStrokes.lab.Thickness = 1.3
		self.navStrokes.hatch.Thickness = if readyCount > 0 then 2.4 else 1.3

		if placedCount == 0 and #creatures > 0 then
			self.objectiveBanner.Text = "💡 Votre terrain est vide — touchez ici pour placer une créature et générer des pièces !"
			self.bannerStroke.Color = hex("#F5C542")
		elseif arcActive then
			self.objectiveBanner.Text = "⚡ Arc conducteur actif ! Éclosion / fusion : Électrique passe de 5 % à 50 % !"
			self.bannerStroke.Color = hex("#FFE14D")
		else
			-- Prochaine piste du Carnet
			local codex = profile.codex or {}
			local discoveredRecipes = codex.discoveredRecipes or {}
			local nextLead = "📖 Explorez le Carnet : achetez un Œuf d'Orage pour découvrir les conducteurs ⚡"
			for _, recId in ipairs(GameConfig.RECIPE_ORDER) do
				if not discoveredRecipes[recId] then
					local rec = GameConfig.RECIPES[recId]
					if rec then
						nextLead = "📖 Piste du Carnet : " .. rec.hintFr
						break
					end
				end
			end
			self.objectiveBanner.Text = nextLead
			self.bannerStroke.Color = hex("#A66BFF")
		end
	end

	-- Mise à jour des boutons de paramètres
	local settings = profile.settings or {}
	local labels: { [string]: string } = {
		muteAnnouncements = "Couper les annonces",
		fastReveal = "Révélation rapide",
		reducedMotion = "Réduire les animations",
	}
	for key, btn in pairs(self.settingButtons) do
		local enabled = settings[key] == true
		btn.Text = "  " .. labels[key] .. " : " .. (if enabled then "OUI ✓" else "NON")
		btn.BackgroundColor3 = if enabled then hex("#1E3A5F") else hex("#1E293B")
		btn.TextColor3 = if enabled then hex("#7DD3FC") else hex("#E2E8F0")
	end
end

return HUDController
