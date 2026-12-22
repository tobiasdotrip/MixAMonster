--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local BigInt = require(SharedFolder:WaitForChild("BigInt"))
local GameConfig = require(SharedFolder:WaitForChild("GameConfig"))
local Guidance = require(SharedFolder:WaitForChild("Guidance"))

local ClientFolder = script.Parent
local UIThemeV3 = require(ClientFolder:WaitForChild("UIThemeV3"))

local EggBar = require(ClientFolder:WaitForChild("EggBar"))
local worldPrompt = require(ClientFolder:WaitForChild("WorldPrompt"))
local HUDController = {}
HUDController.__index = HUDController

export type HUDCallbacks = {
	onPrimaryAction: (() -> ())?,
	onQuickHatch: () -> (),
	onOpenLab: () -> (),
	onOpenInventoryDex: (tabName: string?) -> (),
	onOpenShop: (tabName: string?) -> (),
	onOpenWeather: () -> (),
	onUpdateSetting: (key: string, value: boolean) -> (),
	onReturnHome: (() -> ())?,
	onModalVisibilityChanged: ((isOpen: boolean) -> ())?,
	onHatchEgg:(string)->(),
	onPlaceEgg:(string,number)->(),
	onSelectEgg:(string?)->(),
}

local C = UIThemeV3.COLORS
local F = UIThemeV3.FONTS

local function hexColorOr(hexStr: string, fallback: Color3): Color3
	local ok, col = pcall(Color3.fromHex, hexStr)
	return if ok then col else fallback
end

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

function HUDController.new(screenGui: ScreenGui, callbacks: HUDCallbacks)
	local self = setmetatable({}, HUDController)
	self.gui = screenGui
	self.callbacks = callbacks

	self.settingsOpen = false
	self.hudHiddenForModal = false
	self.offlineExpanded = false
	self.hasOfflinePill = false
	self.hasSubPillText = false
	self.hasReadyEgg = false
	self.lastState = nil :: any
	self.toastCounter = 0

	self:_buildTopRightBar()
	self:_buildOfflinePill()
	self:_buildLeftRail()
	self:_buildRightRail()
	self.eggBar = EggBar.new(screenGui, callbacks)
	self:_buildPrimaryActionZone()
	worldPrompt:GetAttributeChangedSignal("AtLab"):Connect(function()
		self:_updatePrimaryVisibility()
	end)

	self:_buildSettingsPanel()
	self:_buildToastContainer()

	return self
end

function HUDController:_notifyPopoverModalState(wasAnyOpen: boolean)
	local isAnyOpen = self.settingsOpen
	if wasAnyOpen ~= isAnyOpen and self.callbacks.onModalVisibilityChanged then
		self.callbacks.onModalVisibilityChanged(isAnyOpen)
	end
end

----------------------------------------------------------------------
-- 1. Compteur compact haut-droite + bouton Reglages (44x44)
----------------------------------------------------------------------

function HUDController:_buildTopRightBar()
	-- Degage completement le coin haut-gauche Menu/Chat Roblox
	local bar = Instance.new("Frame")
	bar.Name = "TopRightHUD"
	bar.AnchorPoint = Vector2.new(1, 0)
	bar.Position = UDim2.new(1, -12, 0, 8)
	bar.Size = UDim2.new(0, 0, 0, 46)
	bar.AutomaticSize = Enum.AutomaticSize.X
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.ZIndex = 10
	bar.Parent = self.gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = bar

	local coinIcon = UIThemeV3.createPictogram(bar, "coin", 30, 13)
	coinIcon.LayoutOrder = 1

	local amounts = Instance.new("Frame")
	amounts.Name = "Amounts"
	amounts.LayoutOrder = 2
	amounts.BackgroundTransparency = 1
	amounts.AutomaticSize = Enum.AutomaticSize.X
	amounts.Size = UDim2.fromOffset(0, 51)
	amounts.ZIndex = 13
	amounts.Parent = bar
	local rows = Instance.new("UIListLayout")
	rows.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = amounts

	local balLabel = Instance.new("TextLabel")
	balLabel.Name = "BalanceValue"
	balLabel.LayoutOrder = 2
	balLabel.AutomaticSize = Enum.AutomaticSize.X
	balLabel.Size = UDim2.fromOffset(0, 27)
	balLabel.BackgroundTransparency = 1
	balLabel.Font = F.DISPLAY
	balLabel.Text = "0"
	balLabel.TextSize = 26
	UIThemeV3.outline(balLabel, 3)
	balLabel.TextXAlignment = Enum.TextXAlignment.Left
	balLabel.ZIndex = 13
	balLabel.Parent = amounts

	local incLabel = Instance.new("TextLabel")
	incLabel.Name = "IncomeValue"
	incLabel.LayoutOrder = 3
	incLabel.AutomaticSize = Enum.AutomaticSize.X
	incLabel.Size = UDim2.fromOffset(0, 24)
	incLabel.BackgroundTransparency = 1
	incLabel.Font = F.DISPLAY
	incLabel.Text = "+0/s"
	UIThemeV3.outline(incLabel, 2.7)
	incLabel.TextColor3 = C.MINT
	incLabel.TextSize = 22
	incLabel.TextXAlignment = Enum.TextXAlignment.Left
	incLabel.ZIndex = 13
	incLabel.Parent = amounts

	local settingsHandle = UIThemeV3.createButton(bar, {
		name = "SettingsBtnWrap",
		text = "",
		style = "blue",
		size = UDim2.fromOffset(44, 44),
		layoutOrder = 4,
		cornerRadius = 24,
		zIndex = 11,
		onActivated = function()
			self:toggleSettings()
		end,
	})
	settingsHandle.button.Name = "SettingsBtn"

	local gearIcon = UIThemeV3.createPictogram(settingsHandle.button, "settings", 28, 14)
	gearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	gearIcon.Position = UDim2.fromScale(0.5, 0.5)

	self.topBar = bar

	self.balanceValueLabel = balLabel
	self.incomeValueLabel = incLabel
	self.settingsBtn = settingsHandle.button
end

----------------------------------------------------------------------
-- 2. Pilule non bloquante de recompense hors ligne (style V3)
----------------------------------------------------------------------

function HUDController:_buildOfflinePill()
	local holder = Instance.new("Frame")
	holder.Name = "OfflineRewardHolder"
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Position = UDim2.new(1, -12, 0, 58)
	holder.Size = UDim2.new(0, 286, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.ZIndex = 14
	holder.Parent = self.gui

	local hLayout = Instance.new("UIListLayout")
	hLayout.FillDirection = Enum.FillDirection.Vertical
	hLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	hLayout.Padding = UDim.new(0, 6)
	hLayout.Parent = holder

	-- Pilule ivoire/jaune V3 avec ombre solide
	local pillWrap = Instance.new("Frame")
	pillWrap.Name = "OfflinePillWrap"
	pillWrap.LayoutOrder = 1
	pillWrap.Size = UDim2.fromOffset(252, 44)
	pillWrap.BackgroundTransparency = 1
	pillWrap.ZIndex = 15
	pillWrap.Parent = holder

	local pillShadow = UIThemeV3.addSolidShadow(pillWrap, 12, 3, C.INK, 15)
	pillShadow.Size = UDim2.new(1, 0, 1, -2)

	local pill = Instance.new("Frame")
	pill.Name = "OfflinePill"
	pill.Size = UDim2.new(1, 0, 1, -2)
	pill.BackgroundColor3 = C.IVORY
	pill.BorderSizePixel = 0
	pill.ZIndex = 16
	pill.Parent = pillWrap
	UIThemeV3.addCorner(pill, 12)
	UIThemeV3.addBorderStroke(pill, C.INK, 2.5, 0)
	UIThemeV3.addGradient(pill, C.IVORY, hexColorOr("#FFF2B8", C.IVORY), 90)
	UIThemeV3.addTopShine(pill, 12, 17)

	local coinIcon = UIThemeV3.createPictogram(pill, "coin", 20, 18)
	coinIcon.AnchorPoint = Vector2.new(0, 0.5)
	coinIcon.Position = UDim2.new(0, 10, 0.5, 0)

	local openBtn = Instance.new("TextButton")
	openBtn.Name = "OfflineOpenBtn"
	openBtn.Size = UDim2.new(1, -76, 1, 0)
	openBtn.Position = UDim2.fromOffset(34, 0)
	openBtn.BackgroundTransparency = 1
	openBtn.Font = F.UI
	openBtn.Text = "+0 hors ligne"
	openBtn.TextColor3 = C.INK
	openBtn.TextSize = 14
	openBtn.TextTruncate = Enum.TextTruncate.AtEnd
	openBtn.TextXAlignment = Enum.TextXAlignment.Left
	openBtn.Active = true
	openBtn.ZIndex = 18
	openBtn.Parent = pill

	local dismissBtn = Instance.new("TextButton")
	dismissBtn.Name = "OfflineDismissBtn"
	dismissBtn.Size = UDim2.fromOffset(40, 40)
	dismissBtn.AnchorPoint = Vector2.new(1, 0.5)
	dismissBtn.Position = UDim2.new(1, -2, 0.5, 0)
	dismissBtn.BackgroundTransparency = 1
	dismissBtn.Font = F.DISPLAY
	dismissBtn.Text = "×"
	dismissBtn.TextColor3 = C.INK
	dismissBtn.TextSize = 22
	dismissBtn.Active = true
	dismissBtn.ZIndex = 18
	dismissBtn.Parent = pill

	-- Carte detail depliable en style boite ivoire V3
	local detail = UIThemeV3.createCardBox(holder, {
		name = "OfflineDetailCard",
		size = UDim2.new(0, 286, 0, 0),
		cornerRadius = 14,
		zIndex = 15,
	})
	detail.LayoutOrder = 2
	detail.AnchorPoint = Vector2.new(0, 0)
	detail.Position = UDim2.fromOffset(0, 0)
	detail.AutomaticSize = Enum.AutomaticSize.Y
	detail.Visible = false

	local dPad = Instance.new("UIPadding")
	dPad.PaddingLeft = UDim.new(0, 12)
	dPad.PaddingRight = UDim.new(0, 12)
	dPad.PaddingTop = UDim.new(0, 10)
	dPad.PaddingBottom = UDim.new(0, 10)
	dPad.Parent = detail

	local dLayout = Instance.new("UIListLayout")
	dLayout.FillDirection = Enum.FillDirection.Vertical
	dLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dLayout.Padding = UDim.new(0, 10)
	dLayout.Parent = detail

	local detailBody = Instance.new("TextLabel")
	detailBody.Name = "DetailBody"
	detailBody.LayoutOrder = 1
	detailBody.Size = UDim2.new(1, 0, 0, 0)
	detailBody.AutomaticSize = Enum.AutomaticSize.Y
	detailBody.BackgroundTransparency = 1
	detailBody.Font = F.BODY
	detailBody.Text = ""
	detailBody.TextColor3 = C.INK
	detailBody.TextSize = 13
	detailBody.TextWrapped = true
	detailBody.TextXAlignment = Enum.TextXAlignment.Left
	detailBody.ZIndex = 16
	detailBody.Parent = detail

	local function dismissOffline()
		self.hasOfflinePill = false
		self.offlineExpanded = false
		detail.Visible = false
		holder.Visible = false
	end

	local okHandle = UIThemeV3.createButton(detail, {
		name = "OfflineOkBtnWrap",
		text = "Compris",
		style = "blue",
		size = UDim2.new(1, 0, 0, 42),
		layoutOrder = 2,
		textSize = 16,
		cornerRadius = 10,
		zIndex = 16,
		onActivated = dismissOffline,
	})
	okHandle.button.Name = "OfflineOkBtn"

	openBtn.Activated:Connect(function()
		self.offlineExpanded = not self.offlineExpanded
		detail.Visible = self.offlineExpanded
	end)
	dismissBtn.Activated:Connect(dismissOffline)

	self.offlineHolder = holder
	self.offlinePillText = openBtn
	self.offlineDetailCard = detail
	self.offlineDetailBody = detailBody
end

----------------------------------------------------------------------
-- 3. Rail milieu-gauche : Sac & Carnet (+ Chez moi en visite)
----------------------------------------------------------------------

function HUDController:_buildLeftRail()
	local rail = Instance.new("Frame")
	rail.Name = "LeftRail"
	rail.AnchorPoint = Vector2.new(0, 0.5)
	rail.Position = UDim2.new(0, 12, 0.43, 0)
	rail.Size = UDim2.fromOffset(124, 0)
	rail.AutomaticSize = Enum.AutomaticSize.Y
	rail.BackgroundTransparency = 1
	rail.BorderSizePixel = 0
	rail.ZIndex = 11
	rail.Parent = self.gui

	local vLayout = Instance.new("UIListLayout")
	vLayout.FillDirection = Enum.FillDirection.Vertical
	vLayout.SortOrder = Enum.SortOrder.LayoutOrder
	vLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	vLayout.Padding = UDim.new(0, 8)
	vLayout.Parent = rail

	-- Rangee des 2 boutons illustres cote a cote (58x58)
	local row = Instance.new("Frame")
	row.Name = "LeftShortcutsRow"
	row.LayoutOrder = 1
	row.Size = UDim2.fromOffset(124, 58)
	row.BackgroundTransparency = 1
	row.ZIndex = 11
	row.Parent = rail

	local rLayout = Instance.new("UIListLayout")
	rLayout.FillDirection = Enum.FillDirection.Horizontal
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	rLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rLayout.Padding = UDim.new(0, 8)
	rLayout.Parent = row

	local function shortcut(name: string, icon: string, caption: string, style: string, order: number, tab: string)
		local handle = UIThemeV3.createButton(row, {
			name = name .. "Wrap",
			text = "",
			style = style,
			size = UDim2.fromOffset(56, 56),
			layoutOrder = order,
			cornerRadius = 32,
			zIndex = 12,
			onActivated = function()
				self:closeAllPopovers()
				self.callbacks.onOpenInventoryDex(tab)
			end,
		})
		handle.button.Name = name
		local art = UIThemeV3.createPictogram(handle.button, icon, 38, 15)
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = UDim2.fromScale(0.5, 0.44)
		local title, shadow =
			UIThemeV3.createOutlinedTitle(handle.button, caption, 16, UDim2.fromScale(0.5, 0.94), 17, "Caption")
		title.Size = UDim2.fromOffset(72, 24)
		shadow.Size = title.Size
		return handle
	end
	local bagHandle = shortcut("BtnSac", "bag", "Sac", "gold", 1, "inventory")
	local codexHandle = shortcut("BtnCarnet", "codex", "Carnet", "blue", 2, "codex")

	-- 3. Chez moi (visible uniquement en visite d'un voisin, sous Sac/Carnet sans rien decaler)
	local homeHandle = UIThemeV3.createButton(rail, {
		name = "BtnChezMoiWrap",
		text = "",
		style = "blue",
		size = UDim2.fromOffset(124, 44),
		layoutOrder = 2,
		cornerRadius = 11,
		zIndex = 12,
		onActivated = function()
			self:closeAllPopovers()
			if self.callbacks.onReturnHome then
				self.callbacks.onReturnHome()
			end
		end,
	})
	homeHandle.button.Name = "BtnChezMoi"
	homeHandle.root.Visible = false

	local homeContent = Instance.new("Frame")
	homeContent.Size = UDim2.fromScale(1, 1)
	homeContent.BackgroundTransparency = 1
	homeContent.ZIndex = 15
	homeContent.Parent = homeHandle.button

	local homeLayout = Instance.new("UIListLayout")
	homeLayout.FillDirection = Enum.FillDirection.Horizontal
	homeLayout.SortOrder = Enum.SortOrder.LayoutOrder
	homeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	homeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	homeLayout.Padding = UDim.new(0, 6)
	homeLayout.Parent = homeContent

	local homeIcon = UIThemeV3.createPictogram(homeContent, "home", 18, 16)
	homeIcon.LayoutOrder = 1

	local homeLbl = Instance.new("TextLabel")
	homeLbl.Name = "Caption"
	homeLbl.LayoutOrder = 2
	homeLbl.AutomaticSize = Enum.AutomaticSize.X
	homeLbl.Size = UDim2.new(0, 0, 1, 0)
	homeLbl.BackgroundTransparency = 1
	homeLbl.Font = F.DISPLAY
	homeLbl.Text = "Chez moi"
	homeLbl.TextColor3 = C.INK
	homeLbl.TextSize = 15
	homeLbl.ZIndex = 16
	homeLbl.Parent = homeContent

	self.leftRail = rail
	self.bagBtn = bagHandle.button
	self.codexBtn = codexHandle.button
	self.homeBtnWrap = homeHandle.root
	self.homeBtn = homeHandle.button
end

----------------------------------------------------------------------
-- 4. Rail milieu-droite : Meteo / Arc + acces rapides discrets hors tuto
----------------------------------------------------------------------

function HUDController:_buildRightRail()
	local rail = Instance.new("Frame")
	rail.Name = "RightRail"
	rail.AnchorPoint = Vector2.new(1, 0.5)
	rail.Position = UDim2.new(1, -12, 0.43, 0)
	rail.Size = UDim2.fromOffset(122, 0)
	rail.AutomaticSize = Enum.AutomaticSize.Y
	rail.BackgroundTransparency = 1
	rail.BorderSizePixel = 0
	rail.ZIndex = 11
	rail.Parent = self.gui

	local vLayout = Instance.new("UIListLayout")
	vLayout.FillDirection = Enum.FillDirection.Vertical
	vLayout.SortOrder = Enum.SortOrder.LayoutOrder
	vLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	vLayout.Padding = UDim.new(0, 8)
	vLayout.Parent = rail

	-- 1. Pilule Meteo bleu clair #79EDFF (44px)
	local weatherHandle = UIThemeV3.createButton(rail, {
		name = "WeatherBtnWrap",
		text = "",
		style = "blue",
		size = UDim2.fromOffset(116, 44),
		layoutOrder = 1,
		cornerRadius = 12,
		zIndex = 12,
		onActivated = function()
			self:closeAllPopovers()
			self.callbacks.onOpenWeather()
		end,
	})
	weatherHandle.button.Name = "WeatherBtn"

	local wRow = Instance.new("Frame")
	wRow.Name = "WeatherContent"
	wRow.Size = UDim2.new(1, -14, 1, 0)
	wRow.Position = UDim2.fromOffset(7, 0)
	wRow.BackgroundTransparency = 1
	wRow.ZIndex = 15
	wRow.Parent = weatherHandle.button

	local wLayout = Instance.new("UIListLayout")
	wLayout.FillDirection = Enum.FillDirection.Horizontal
	wLayout.SortOrder = Enum.SortOrder.LayoutOrder
	wLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	wLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	wLayout.Padding = UDim.new(0, 6)
	wLayout.Parent = wRow

	-- Conteneur fixe des 4 pictogrammes meteo natifs (bascule Visible sans detruire/recreer)
	local iconSlot = Instance.new("Frame")
	iconSlot.Name = "WeatherIconSlot"
	iconSlot.LayoutOrder = 1
	iconSlot.Size = UDim2.fromOffset(20, 20)
	iconSlot.BackgroundTransparency = 1
	iconSlot.ZIndex = 16
	iconSlot.Parent = wRow

	local wIcons: { [string]: Frame } = {}
	for _, kind in ipairs({ "weather_clear", "weather_storm", "weather_blizzard", "weather_boreal" }) do
		local ic = UIThemeV3.createPictogram(iconSlot, kind, 20, 16)
		ic.Visible = (kind == "weather_clear")
		wIcons[kind] = ic
	end

	local wLabel = Instance.new("TextLabel")
	wLabel.Name = "WeatherLabel"
	wLabel.LayoutOrder = 2
	wLabel.AutomaticSize = Enum.AutomaticSize.X
	wLabel.Size = UDim2.new(0, 0, 1, 0)
	wLabel.BackgroundTransparency = 1
	wLabel.Font = F.UI
	wLabel.Text = "Calme"
	wLabel.TextColor3 = C.INK
	wLabel.TextSize = 16
	UIThemeV3.outline(wLabel, 2)
	wLabel.ZIndex = 16
	wLabel.Parent = wRow

	-- 2. Pastilles rapides discretes Labo & Oeufs (masquees pendant les 2 premiers oeufs step < 3)
	local quickRow = Instance.new("Frame")
	quickRow.Name = "QuickMachinesRow"
	quickRow.LayoutOrder = 2
	quickRow.Size = UDim2.fromOffset(96, 0)
	quickRow.AutomaticSize = Enum.AutomaticSize.Y
	quickRow.BackgroundTransparency = 1
	quickRow.Visible = false
	quickRow.ZIndex = 11
	quickRow.Parent = rail

	local qLayout = Instance.new("UIListLayout")
	qLayout.FillDirection = Enum.FillDirection.Vertical
	qLayout.SortOrder = Enum.SortOrder.LayoutOrder
	qLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	qLayout.Padding = UDim.new(0, 6)
	qLayout.Parent = quickRow

	local function buildQuickPill(name: string, iconKind: string, text: string, order: number, onClick: () -> ())
		local handle = UIThemeV3.createButton(quickRow, {
			name = name .. "Wrap",
			text = "",
			style = if order==1 then "berry" else "gold",
			size = UDim2.fromOffset(96, 42),
			layoutOrder = order,
			cornerRadius = 10,
			zIndex = 12,
			onActivated = function()
				self:closeAllPopovers()
				onClick()
			end,
		})
		handle.button.Name = name

		local inner = Instance.new("Frame")
		inner.Size = UDim2.new(1, -12, 1, 0)
		inner.Position = UDim2.fromOffset(6, 0)
		inner.BackgroundTransparency = 1
		inner.ZIndex = 15
		inner.Parent = handle.button

		local iLay = Instance.new("UIListLayout")
		iLay.FillDirection = Enum.FillDirection.Horizontal
		iLay.SortOrder = Enum.SortOrder.LayoutOrder
		iLay.HorizontalAlignment = Enum.HorizontalAlignment.Center
		iLay.VerticalAlignment = Enum.VerticalAlignment.Center
		iLay.Padding = UDim.new(0, 5)
		iLay.Parent = inner

		local ic = UIThemeV3.createPictogram(inner, iconKind, 22, 16)
		ic.LayoutOrder = 1

		local lb = Instance.new("TextLabel")
		lb.Name = "Caption"
		lb.LayoutOrder = 2
		lb.AutomaticSize = Enum.AutomaticSize.X
		lb.Size = UDim2.new(0, 0, 1, 0)
		lb.BackgroundTransparency = 1
		lb.Font = F.UI
		lb.Text = text
		lb.TextColor3 = C.INK
		lb.TextSize = 16
		UIThemeV3.outline(lb, 2)
		lb.ZIndex = 16
		lb.Parent = inner

		return handle
	end

	local labQuick = buildQuickPill("BtnLaboQuick", "lab", "Labo", 1, function()
		self.callbacks.onOpenLab()
	end)
	local eggsQuick = buildQuickPill("BtnEggsQuick", "egg", "Œufs", 2, function()
		self.callbacks.onOpenShop("eggs")
	end)

	self.rightRail = rail
	self.weatherHandle = weatherHandle
	self.weatherBtn = weatherHandle.button
	self.weatherIcons = wIcons
	self.weatherLabel = wLabel
	self.quickMachinesRow = quickRow
	self.labQuickBtn = labQuick.button
	self.eggsQuickBtn = eggsQuick.button
end

----------------------------------------------------------------------
-- 5. Zone bas-centre (~81 % hauteur) : 1 gros CTA jaune + sous-etiquette
----------------------------------------------------------------------

function HUDController:_buildPrimaryActionZone()
	local primaryHandle = UIThemeV3.createButton(self.gui, {
		name = "BtnPrimaryActionWrap",
		text = "Éclore",
		style = "cta",
		size = UDim2.fromOffset(168, 43),
		position = UDim2.new(0.5,0,1,-89),
		anchorPoint = Vector2.new(0.5, 0.5),
		textSize = 23,
		cornerRadius = 16,
		zIndex = 12,
		useDisplayFont = true,
		onActivated = function()
			self:closeAllPopovers()
			if self.hasReadyEgg then
				self.callbacks.onQuickHatch()
			elseif self.callbacks.onPrimaryAction then
				self.callbacks.onPrimaryAction()
			else
				self.callbacks.onQuickHatch()
			end
		end,
	})
	primaryHandle.button.Name = "BtnPrimaryAction"

	-- Pastille compteur d'oeufs prets (uniquement visible s'il y a >= 2 oeufs prets sur socle)
	local readyBadge = Instance.new("TextLabel")
	readyBadge.Name = "ReadyBadge"
	readyBadge.Size = UDim2.fromOffset(24, 24)
	readyBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	readyBadge.Position = UDim2.new(1, -4, 0, 2)
	readyBadge.BackgroundColor3 = C.GREEN_OK
	readyBadge.Font = F.UI
	readyBadge.Text = "2"
	readyBadge.TextColor3 = C.WHITE
	readyBadge.TextSize = 13
	readyBadge.Visible = false
	readyBadge.ZIndex = 17
	readyBadge.Parent = primaryHandle.root
	UIThemeV3.addCorner(readyBadge, 999)
	UIThemeV3.addBorderStroke(readyBadge, C.INK, 2, 0)

	-- Petite etiquette translucide contextuelle sous le CTA (ex: Oeuf de Clairiere, Brindille + Braison)
	local subPill, subLabel = UIThemeV3.createPillTag(self.gui, {
		name = "ContextSubPill",
		text = "Œuf de Clairière",
		style = "plain",
		position = UDim2.new(0.5,0,1,-88),
		anchorPoint = Vector2.new(0.5, 0.5),
		textSize = 13,
		zIndex = 12,
		minWidth = 88,
	})
	subPill.Size = UDim2.fromOffset(0, 24)
	subPill.BackgroundTransparency = 1
	subLabel.TextSize = 19
	UIThemeV3.outline(subLabel, 2)

	self.primaryHandle = primaryHandle
	self.primaryBtn = primaryHandle.button
	self.readyBadge = readyBadge
	self.contextSubPill = subPill
	self.contextSubLabel = subLabel
end

----------------------------------------------------------------------
function HUDController:closeAllPopovers()

	self:closeSettings()
end

function HUDController:isPopoverOpen(): boolean
	return self.settingsOpen == true
end

----------------------------------------------------------------------
-- 7. Panneau Reglages de confort (100 % V3)
----------------------------------------------------------------------

function HUDController:_buildSettingsPanel()
	local overlay = UIThemeV3.createShadeBackdrop(self.gui, "SettingsOverlay", 34, function()
		self:closeSettings()
	end)

	local panel = UIThemeV3.createCardBox(overlay, {
		name = "SettingsPanel",
		size = UDim2.new(0.84, 0, 0.79, 0),
		position = UDim2.new(0.5, 0, 0.54, 0),
		anchorPoint = Vector2.new(0.5, 0.5),
		cornerRadius = 16,
		zIndex = 35,
	})

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(446, 330)
	sc.MinSize = Vector2.new(270, 222)
	sc.Parent = panel

	UIThemeV3.createOutlinedTitle(panel, "Réglages", 30, UDim2.fromScale(0.5, 0), 37, "SettingsTitle")
	local close = UIThemeV3.createCloseButton(panel, function()
		self:closeSettings()
	end, 42)
	close.root.Position = UDim2.new(1, 9, 0, -15)
	local list = Instance.new("Frame")
	list.Position = UDim2.fromOffset(24, 42)
	list.Size = UDim2.new(1, -48, 1, -66)
	list.BackgroundTransparency = 1
	list.ZIndex = 36
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 16)
	layout.Parent = list

	local toggles = {
		{ key = "muteAnnouncements", label = "Annonces", order = 1 },
		{ key = "fastReveal", label = "Révélation rapide", order = 2 },
		{ key = "reducedMotion", label = "Mouvement réduit", order = 3 },
	}
	self.settingRows = {} :: { [string]: { btn: TextButton, switchBg: Frame, knob: Frame, stateLbl: TextLabel } }

	for _, t in ipairs(toggles) do
		local row = Instance.new("TextButton")
		row.Name = "Toggle_" .. t.key
		row.LayoutOrder = t.order
		row.Size = UDim2.new(1, 0, 1 / 3, -11)
		row.BackgroundColor3 = C.IVORY_SOFT
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.Active = true
		row.ZIndex = 37
		row.Parent = list
		UIThemeV3.addCorner(row, 12)


		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -96, 1, 0)
		lbl.Position = UDim2.fromOffset(14, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = F.DISPLAY
		lbl.Text = t.label
		lbl.TextColor3 = C.INK
		lbl.TextSize = 19
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 38
		lbl.Parent = row

		-- Interrupteur visuel double-code (couleur + position du curseur + texte OUI/NON)
		local switchBg = Instance.new("Frame")
		switchBg.Name = "SwitchBg"
		switchBg.Size = UDim2.fromOffset(78, 34)
		switchBg.AnchorPoint = Vector2.new(1, 0.5)
		switchBg.Position = UDim2.new(1, -12, 0.5, 0)
		switchBg.BackgroundColor3 = C.DISABLED_BG
		switchBg.BorderSizePixel = 0
		switchBg.ZIndex = 38
		switchBg.Parent = row
		UIThemeV3.addCorner(switchBg, 999)
		UIThemeV3.addBorderStroke(switchBg, C.INK, 1.8, 0)

		local knob = Instance.new("Frame")
		knob.Name = "Knob"
		knob.Size = UDim2.fromOffset(26, 26)
		knob.AnchorPoint = Vector2.new(0, 0.5)
		knob.Position = UDim2.new(0, 4, 0.5, 0)
		knob.BackgroundColor3 = C.WHITE
		knob.BorderSizePixel = 0
		knob.ZIndex = 40
		knob.Parent = switchBg
		UIThemeV3.addCorner(knob, 999)
		UIThemeV3.addBorderStroke(knob, C.INK, 1.6, 0)

		local stateLbl = Instance.new("TextLabel")
		stateLbl.Name = "StateBadge"
		stateLbl.Size = UDim2.new(1, -28, 1, 0)
		stateLbl.Position = UDim2.fromOffset(26, 0)
		stateLbl.BackgroundTransparency = 1
		stateLbl.Font = F.UI
		stateLbl.Text = "NON"
		stateLbl.TextColor3 = C.INK
		stateLbl.TextSize = 15
		UIThemeV3.outline(stateLbl, 1.5)
		stateLbl.ZIndex = 39
		stateLbl.Parent = switchBg

		row.Activated:Connect(function()
			local current = false
			if self.lastState and self.lastState.profile and self.lastState.profile.settings then
				current = self.lastState.profile.settings[t.key] == true
			end
			self.callbacks.onUpdateSetting(t.key, not current)
		end)

		self.settingRows[t.key] = { btn = row, switchBg = switchBg, knob = knob, stateLbl = stateLbl }
	end

	self.settingsOverlay = overlay
	self.settingsPanel = panel
end

----------------------------------------------------------------------
-- 8. Toasts discrets haut-centre (ne masquent jamais le CTA ni la croix)
----------------------------------------------------------------------

function HUDController:_buildToastContainer()
	local holder = Instance.new("Frame")
	holder.Name = "ToastContainer"
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 62)
	holder.Size = UDim2.new(0.56, 0, 0, 110)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 100
	holder.Parent = self.gui

	local sc = Instance.new("UISizeConstraint")
	sc.MaxSize = Vector2.new(340, 120)
	sc.MinSize = Vector2.new(200, 40)
	sc.Parent = holder

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder

	self.toastContainer = holder
end

function HUDController:toggleSettings()
	local wasOpen = self.settingsOpen
	self.settingsOpen = not self.settingsOpen
	self.settingsOverlay.Visible = self.settingsOpen
	self:_notifyPopoverModalState(wasOpen)
end

function HUDController:closeSettings()
	if not self.settingsOpen then
		return
	end
	local wasOpen = self.settingsOpen
	self.settingsOpen = false
	self.settingsOverlay.Visible = false
	self:_notifyPopoverModalState(wasOpen)
end

function HUDController:_updatePrimaryVisibility()
	local atLab = worldPrompt:GetAttribute("AtLab") and self.lastState and #self.lastState.carried > 0
	self.primaryHandle.root.Visible = not self.hudHiddenForModal and not self.hasSubPillText and not atLab
	self.contextSubPill.Visible = not self.hudHiddenForModal and self.hasSubPillText
end

function HUDController:setHudVisibleForModal(hidden: boolean)
	self.hudHiddenForModal = hidden == true
	local show = not self.hudHiddenForModal
	self.topBar.Visible = show
	self.leftRail.Visible = show
	self.rightRail.Visible = show
	self.eggBar.root.Visible = show
	self:_updatePrimaryVisibility()
	self.offlineHolder.Visible = show and self.hasOfflinePill
end

function HUDController:showToast(message: string, accentColor: Color3?, isAnnouncement: boolean?)
	local st = self.lastState
	local settings = st and st.profile and st.profile.settings or {}
	if isAnnouncement and (settings.muteAnnouncements or self.hudHiddenForModal) then
		return
	end

	for _, old in self.toastContainer:GetChildren() do
		if old:IsA("TextLabel") then
			old:Destroy()
		end
	end
	self.toastCounter += 1
	local reduced = settings.reducedMotion == true

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast_" .. tostring(self.toastCounter)
	toast.LayoutOrder = self.toastCounter
	toast.Size = UDim2.new(1, 0, 0, 0)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.BackgroundTransparency = 1
	toast.Text = message
	toast.TextSize = 21
	local stroke = UIThemeV3.outline(toast, 2.7)
	if accentColor and accentColor.R > 0.75 and accentColor.G < 0.5 then
		toast.TextColor3 = Color3.fromHex("FFAD9F")
	end
	toast.TextWrapped = true
	toast.ZIndex = 29
	toast.Parent = self.toastContainer
	task.delay(2.4, function()
		if not toast.Parent then
			return
		end
		if reduced then
			toast:Destroy()
		else
			local tw = TweenService:Create(toast, TweenInfo.new(0.28), {
				TextTransparency = 1,
			})
			TweenService:Create(stroke, TweenInfo.new(0.28), {
				Transparency = 1,
			}):Play()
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


	self.offlinePillText.Text = string.format("+%s hors ligne", compact)
	self.offlineDetailBody.Text =
		string.format("+%s pièces reçues en %s\n50 %% des gains · 4 h max", compact, formatDurationFr(capped))
	self.hasOfflinePill = true
	self.offlineExpanded = false
	self.offlineDetailCard.Visible = false
	self.offlineHolder.Visible = not self.hudHiddenForModal
end

----------------------------------------------------------------------
-- 9. Mise a jour reactive de l'etat HUD
----------------------------------------------------------------------

local function formatShortCtaVerb(guidance: any): string
	local aType = tostring(guidance.actionType or "")
	local payload = guidance.actionPayload or {}

	if aType == "hatch" then
		return "Éclore"
	elseif aType == "wait_egg" then
		local rem = math.max(1, math.floor(tonumber(guidance.waitRemainingSec) or 1))
		return string.format("En cours · %d s", rem)
	elseif aType == "fuse" then
		return "Ouvrir le sac"
	elseif aType == "place_creature" then
		return "Placer"
	elseif aType == "buy_egg" then
		return "Œuf gratuit"
	elseif aType == "open_shop" then
		if payload.selectEggId == "egg_storm" then
			return "Œuf d'Orage"
		elseif payload.selectEggId == "egg_abyss" then
			return "Nébuleuse"
		elseif payload.tab == "upgrades" then
			return "Améliorer"
		end
		return "Voir les œufs"
	elseif aType == "open_weather" then
		return "Météo"
	elseif aType == "open_inventory" then
		return "Voir le sac"
	elseif aType == "open_codex" then
		return "Carnet"
	end
	return tostring(guidance.ctaLabel or "Voir les œufs")
end

function HUDController:update(state: { [string]: any })
	self.lastState = state
	local profile = state.profile
	if not profile then
		return
	end

	-- 1. Solde et revenu
	local coinsBi = parseBig(profile.coins)
	local cpsBi = parseBig(state.coinsPerSec or state.activeCoinsPerSec or "0")

	self.balanceValueLabel.Text = BigInt.formatCompactFloor(coinsBi)
	self.incomeValueLabel.Text = "+" .. BigInt.formatCompactFloor(cpsBi) .. "/s"



	-- 2. Pilule Meteo / Arc conducteur (bord milieu-droite)
	local weatherId = tostring(state.effectiveWeather or state.plotWeather or state.weather or "clear")
	local wDef = GameConfig.WEATHER[weatherId] or GameConfig.WEATHER.clear
	local arcActive = state.myArcActive == true
	local arcInZone = state.plotArcState ~= nil and state.plotArcState.incubatorInZone == true
	local shortWeather = if weatherId == "boreal" then "Boréale" else wDef.nameFr

	local activeIconKind = "weather_clear"
	if arcActive or weatherId == "storm" then
		activeIconKind = "weather_storm"
	elseif weatherId == "blizzard" then
		activeIconKind = "weather_blizzard"
	elseif weatherId == "boreal" then
		activeIconKind = "weather_boreal"
	end

	for kind, iconFrame in pairs(self.weatherIcons) do
		iconFrame.Visible = (kind == activeIconKind)
	end

	if arcActive and arcInZone then
		self.weatherLabel.Text = "Arc actif"
	elseif arcActive then
		self.weatherLabel.Text = "Arc"
	else
		self.weatherLabel.Text = shortWeather
	end

	-- Acces rapides machines hors tutoriel (masques pendant les 2 premiers oeufs pour garder le cadre 1 pur)
	local tut = profile.tutorial or {}
	local tutStep = tonumber(tut.step) or 0
	local showQuickMachines = tutStep >= 2 or tut.firstFusionDone == true
	self.quickMachinesRow.Visible = showQuickMachines

	-- 3. Oeufs prets / en incubation (filtre STRICT slotIndex ~= nil)
	local nowSec = tonumber(state.serverTime) or os.time()
	local readyCount = 0
	local firstReadyEgg: any = nil
	for _, egg in ipairs(profile.pendingEggs or {}) do
		if egg.slotIndex ~= nil then
			local readyAt = tonumber(egg.readyAt) or 0
			if readyAt <= nowSec then
				readyCount += 1
				if not firstReadyEgg then
					firstReadyEgg = egg
				end
			end
		end
	end
	self.hasReadyEgg = readyCount > 0 and #state.carried == 0
	self.readyBadge.Visible = self.hasReadyEgg and readyCount > 1
	self.readyBadge.Text = tostring(readyCount)

	-- 4. Bouton CTA bas-centre + sous-etiquette contextuelle
	local guidance = state.guidance
	if type(guidance) ~= "table" then
		guidance = Guidance.compute(state, state.pinnedRecipeId)
	end

	if firstReadyEgg then
		-- Priorite absolue a l'oeuf pret meme si une recette est epinglee
		self.primaryHandle.setStyle("cta")
		self.primaryHandle.setText("Éclore")
	elseif guidance.isWaitState == true then
		self.primaryHandle.setStyle("ivory")
		self.primaryHandle.setText(formatShortCtaVerb(guidance))
	else
		self.primaryHandle.setStyle("cta")
		self.primaryHandle.setText(formatShortCtaVerb(guidance))
	end

	if #state.carried > 0 then
		self.primaryHandle.setText("Aller au labo")
		self.primaryHandle.setStyle("berry")
	end
	self.eggBar:render(state)
	local selected = self.eggBar.selected
	local hint = ""
	if selected then
		if self.eggBar.hasFree then
			hint = "Choisis un socle"
		elseif not firstReadyEgg then
			self.primaryHandle.setText("Libérer un socle")
			self.primaryHandle.setStyle("blue")
		end
	elseif guidance.actionType == "wait_egg" and not firstReadyEgg and #state.carried == 0 then
		hint = "Éclosion en cours"
	end
	self.hasSubPillText = hint ~= ""
	self.contextSubLabel.Text = hint
	self:_updatePrimaryVisibility()

	-- 5. Bouton Chez moi sous Sac/Carnet uniquement en visite d'un voisin
	self.homeBtnWrap.Visible = (state.isVisitingNeighbor == true)

	-- 6. Interrupteurs des reglages de confort
	local settings = profile.settings or {}
	for key, row in pairs(self.settingRows) do
		local enabled = if key == "muteAnnouncements" then settings[key] ~= true else settings[key] == true
		row.switchBg.BackgroundColor3 = if enabled then Color3.fromHex("27CD58") else Color3.fromHex("F24451")
		row.knob.Position = if enabled then UDim2.new(1, -30, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)
		row.stateLbl.Text = if enabled then "OUI" else "NON"
		row.stateLbl.TextColor3 = C.WHITE
		row.stateLbl.Position = if enabled then UDim2.fromOffset(6, 0) else UDim2.fromOffset(26, 0)
	end
end

return HUDController
