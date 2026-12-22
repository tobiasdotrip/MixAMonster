--!strict
local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local Input = game:GetService("UserInputService")
local Theme = require(script.Parent:WaitForChild("UIThemeV3"))

local RunService = game:GetService("RunService")
local gui = Instance.new("ScreenGui")
gui.Name = "WorldPrompt"
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = -1
gui.ResetOnSpawn = false

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local button = Instance.new("TextButton")
button.Name = "Interact"
button.Size = UDim2.fromOffset(205, 52)
button.Visible = false
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.BackgroundTransparency = 1
button.Text = ""
button.AutoButtonColor = false
button.Selectable = false
button.Parent = gui

local label, shadow = Theme.createOutlinedTitle(button, "", 24, UDim2.fromScale(0.5, 0.5), 2)
label.RichText = true
label.Size = UDim2.fromScale(1, 1)
shadow.Size = label.Size
local current: ProximityPrompt? = nil
local track: RBXScriptConnection?
local sign: BillboardGui?
local function hide()
	if track then
		track:Disconnect()
		track = nil
	end
	if sign and sign.Parent then
		sign.Enabled = true
	end
	sign = nil
	current = nil
	button.Visible = false
	gui:SetAttribute("AtLab", false)
end

Prompts.PromptShown:Connect(function(prompt, inputType)
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") or not part:GetAttribute("WorldAction") then
		return
	end
	hide()
	current = prompt
	gui:SetAttribute("AtLab", part:GetAttribute("WorldAction") == "OpenLab")
	local key = ""
	if inputType == Enum.ProximityPromptInputType.Keyboard then
		key = Input:GetStringForKeyCode(prompt.KeyboardKeyCode)
		if key == "" then
			key = prompt.KeyboardKeyCode.Name
		end
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		key = Input:GetStringForKeyCode(prompt.GamepadKeyCode)
		if key == "" then
			key = prompt.GamepadKeyCode.Name
		end
		key = key:gsub("^Button", "")
	end
	local verb = prompt.ActionText
	shadow.Text = if key == "" then verb else key .. "  " .. verb
	label.Text = if key == "" then verb else '<font color="#FFE553">' .. key .. "</font>  " .. verb
	local marker = part:FindFirstChild("WorldSign") or part:FindFirstChild("LocalMarker")
	if marker and marker:IsA("BillboardGui") and marker.Enabled then
		marker.Enabled = false
		sign = marker
	end
	local height = if marker then 6.5 else math.clamp(part.Size.Y / 2 + 3.8, 4, 7)
	track = RunService.RenderStepped:Connect(function()
		if not prompt:IsDescendantOf(workspace) then
			hide()
			return
		end
		if not gui.Enabled then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local point, inView = camera:WorldToViewportPoint(part.Position + Vector3.yAxis * height)
		local screen = camera.ViewportSize
		button.Visible = inView
			and not (
				camera.CameraType == Enum.CameraType.Scriptable and part:GetAttribute("WorldAction") == "SelectSlot"
			)
		if button.Visible then
			button.Position = UDim2.fromOffset(
				math.clamp(point.X, 105, math.max(105, screen.X - 105)),
				math.clamp(point.Y, 76, math.max(76, screen.Y * 0.68))
			)
		end
	end)
end)

Prompts.PromptHidden:Connect(function(prompt)
	if current == prompt then
		hide()
	end
end)

button.Activated:Connect(function()
	local prompt = current
	if gui.Enabled and prompt and prompt.Enabled and prompt.ClickablePrompt then
		prompt:InputHoldBegin()
		prompt:InputHoldEnd()
	end
end)

return gui
