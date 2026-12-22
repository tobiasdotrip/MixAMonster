local Input = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Config = require(game.ReplicatedStorage.Shared.GameConfig)
local Theme = require(script.Parent.UIThemeV3)
local Portrait = require(script.Parent.PortraitReveal)

local EggBar = {}
EggBar.__index = EggBar
local keys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }

function EggBar.new(gui, callbacks)
	local self = setmetatable({ buttons = {}, markers = {}, callbacks = callbacks }, EggBar)
	local root = Instance.new("Frame")
	root.Name = "EggBar"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -9)
	root.Size = UDim2.fromOffset(266, 48)
	root.BackgroundTransparency = 1
	root.ZIndex = 14
	root.Parent = gui
	self.root = root
	local keysRow = Instance.new("Frame", root)
	keysRow.Name = "Slots"
	keysRow.BackgroundTransparency = 1
	keysRow.Size = UDim2.fromScale(1, 1)
	local row = Instance.new("UIListLayout", keysRow)
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.Padding = UDim.new(0, 6)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	for i = 1, Config.EGG_BAR_SIZE do
		local item = Theme.createButton(keysRow, {
			name = "Key" .. i,
			style = "notice",
			size = UDim2.fromOffset(47, 47),
			layoutOrder = i,
			zIndex = 14,
			onActivated = function()
				self:select(i)
			end,
		})
		local number = Instance.new("TextLabel")
		number.Name = "Number"
		number.BackgroundTransparency = 1
		number.Size = UDim2.fromOffset(16, 18)
		number.Position = UDim2.fromOffset(-3, -5)
		number.Text = tostring(i)
		number.TextSize = 15
		number.ZIndex = 22
		Theme.outline(number, 2)
		number.Parent = item.button
		self.buttons[i] = item
	end
	local input = Input.InputBegan:Connect(function(event, handled)
		if handled or not root.Visible or Input:GetFocusedTextBox() then
			return
		end
		local index = table.find(keys, event.KeyCode)
		if index then
			self:select(index)
		end
	end)
	root.Destroying:Connect(function()
		input:Disconnect()
		self:clearTargets()
	end)
	return self
end

function EggBar:clearTargets()
	if self.track then
		self.track:Disconnect()
		self.track = nil
	end
	for _, mark in self.markers do
		mark:Destroy()
	end
	table.clear(self.markers)
end

function EggBar:select(key)
	local item = self.buttons[key]
	if not item.egg then
		return
	end
	local id = item.egg.eggInstanceId
	self.selected = if id == self.selected then nil else id
	self:render(self.state)
	self.callbacks.onSelectEgg(self.selected)
end

function EggBar:target(i, egg)
	local mark = self.markers[i]
	if not mark then
		mark = Instance.new("TextButton")
		mark.Name = "PlaceEgg_" .. i
		mark.BackgroundTransparency = 1
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Visible = false
		mark.Text = ""
		mark.ZIndex = 9
		mark.Parent = self.root
		local name = Theme.createOutlinedTitle(mark, "", 16, UDim2.fromScale(0.5, 0.28), 10, "EggName")
		local action = Theme.createOutlinedTitle(mark, "", 18, UDim2.fromScale(0.5, 0.73), 12, "Action")
		name.Size = UDim2.fromOffset(155, 24)
		action.Size = UDim2.fromOffset(80, 40)
		mark.Activated:Connect(function()
			local placed = Config.eggOnSlot(self.state.profile, i)
			if placed then
				if placed.readyAt <= self.state.serverTime then
					self.callbacks.onHatchEgg(placed.eggInstanceId)
				end
			elseif self.selected then
				self.callbacks.onPlaceEgg(self.selected, i)
			end
		end)
		self.markers[i] = mark
	end
	local action = mark.Action
	mark.EggName.Visible = egg ~= nil
	mark.EggName_Shadow.Visible = false
	mark.Action_Shadow.Visible = false
	if egg then
		mark.Size = UDim2.fromOffset(106, 45)
		local left = math.max(0, egg.readyAt - self.state.serverTime)
		mark.EggName.Text = Config.EGGS[egg.eggId].nameFr:gsub("^Œuf d[e']%s*", "")
		action.Position = UDim2.fromScale(0.5, 0.73)
		action.TextSize = 17
		action.TextColor3 = if left > 0 then Color3.fromHex("FFE557") else Color3.fromHex("91FF60")
		action.Text = if left > 0 then string.format("%d:%02d", math.floor(left / 60), left % 60) else "Prêt !"
	else
		mark.Size = UDim2.fromOffset(62, 48)
		action.Text = "+"
		action.Position = UDim2.fromScale(0.5, 0.5)
		action.TextSize = 38
		action.TextColor3 = Color3.fromHex("B7FF53")
	end
	if self.track then
		return
	end
	self.track = RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not self.root.Visible or not cam then
			return
		end
		for slot, button in self.markers do
			local part = self.pads[slot]
			if part and part.Parent then
				local hasEgg = button.EggName.Visible
				local point, visible =
					cam:WorldToScreenPoint(part.Position + Vector3.yAxis * (if hasEgg then 3.9 else 0.35))
				local at = Vector2.new(point.X, point.Y - (if hasEgg then 22 else 0)) - self.root.AbsolutePosition
				button.Position = UDim2.fromOffset(at.X, at.Y)
				button.Visible = visible and point.Z < 65 and at.Y < -12
			else
				button.Visible = false
			end
		end
	end)
end

function EggBar:render(state)
	self.state = state
	local profile = state.profile
	local byKey = {}
	local selected = nil
	for _, egg in profile.pendingEggs do
		if egg.quickSlot then
			byKey[egg.quickSlot] = egg
			if self.selected == egg.eggInstanceId then
				selected = egg
			end
		end
	end
	if not selected then
		self.selected = nil
	end
	for i, item in self.buttons do
		local egg = byKey[i]
		if (item.egg and item.egg.eggInstanceId) ~= (egg and egg.eggInstanceId) then
			if item.view then
				item.view:Destroy()
				item.view = nil
			end
			if egg then
				item.view = Portrait.createEggPortrait(
					item.button,
					{
						eggId = egg.eggId,
						transparentBg = true,
						sizeUdim = UDim2.fromOffset(44, 46),
						position = UDim2.fromOffset(1, -2),
						zIndex = 18,
					}
				)
			end
		end
		item.egg = egg
		item.setStyle(if not egg then "notice" elseif egg == selected then "gold" else "blue")
		item.button.Active = egg ~= nil
		item.button.Selectable = egg ~= nil
	end
	local world = workspace:FindFirstChild("MixAMonsterWorld")
	local plot = world and world:FindFirstChild("Plot_" .. tostring(state.homePlotIndex or state.plotIndex))
	local slots = plot and plot:FindFirstChild("Slots")

	self.pads = {}
	self.hasFree = false
	if not slots then
		return
	end
	for i = 1, profile.upgrades.plotSlots do
		local pad = slots:FindFirstChild("Slot_" .. i)
		if not pad then
			continue
		end
		local egg = Config.eggOnSlot(profile, i)
		local ready = egg and egg.readyAt <= state.serverTime
		local free = selected and Config.slotFree(profile, i)
		local prompt = pad:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt then
			prompt.ActionText = if ready then "Éclore" else "Poser"
			prompt.Enabled = ready == true or free == true
		end
		if free then
			self.hasFree = true
		end
		if free or egg then
			self.pads[i] = pad
			self:target(i, egg)
		elseif self.markers[i] then
			self.markers[i]:Destroy()
			self.markers[i] = nil
		end
	end
	if not next(self.markers) then
		self:clearTargets()
	end
end

return EggBar
