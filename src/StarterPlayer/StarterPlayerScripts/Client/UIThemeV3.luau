--!strict
local RunService = game:GetService("RunService")

local UIThemeV3 = {}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

UIThemeV3.COLORS = table.freeze({
	INK = hex("#123354"),
	STROKE_TITLE = hex("#143250"),
	IVORY = hex("#FFFFFF"),
	IVORY_BOX = hex("#F8FCFF"),
	IVORY_SOFT = hex("#E2F4FF"),
	COUNTER_BG = hex("#163652"),
	COUNTER_SHADOW = hex("#102840"),
	MINT = hex("#9DFACA"),
	COIN_GOLD = hex("#FFD700"),
	COIN_BORDER = hex("#FFAB17"),
	COIN_SHINE = hex("#FFF392"),
	CTA_TOP = hex("#FFF47C"),
	CTA_BOT = hex("#FFB51E"),
	BLUE_BTN = hex("#79EDFF"),
	BLUE_BTN_BOT = hex("#58D9F5"),
	TILE_TOP = hex("#ACF6FF"),
	TILE_BOT = hex("#46A3F6"),
	TILE_SEL_TOP = hex("#FFF695"),
	TILE_SEL_BOT = hex("#FFAD31"),
	CLOSE_CORAL = hex("#FF7462"),
	CLOSE_CORAL_BOT = hex("#E85846"),
	SHADE = hex("#09254B"),
	NOTICE_BG = hex("#173651"),
	DISABLED_BG = hex("#D7E4EB"),
	DISABLED_INK = hex("#475F79"),
	WHITE = Color3.new(1, 1, 1),
	GREEN_OK = hex("#008558"),
	CORAL_WARN = hex("#E04F45"),
	CYAN_ARC = hex("#B8FFFF"),
	MUTED_ARC = hex("#92ADBB"),
	SUN_LIGHT = hex("#FFF1AD"),
	SUN_DARK = hex("#FFD572"),
	SUN_CORE = hex("#FFFBD6"),
	ICE_LIGHT = hex("#4ABDFF"),
	ICE_DARK = hex("#39A5EE"),
	ICE_CORE = hex("#B5F4FF"),
	ELEC_LIGHT = hex("#FFE866"),
	ELEC_DARK = hex("#38C8F5"),
	ELEC_CORE = hex("#FFFBD6"),
	GALAXY_LIGHT = hex("#8F62F7"),
	GALAXY_DARK = hex("#4A2B9C"),
	GALAXY_CORE = hex("#E8D4FF"),
	VOID_LIGHT = hex("#5A328A"),
	VOID_DARK = hex("#23113D"),
	VOID_CORE = hex("#B984FF"),
})

UIThemeV3.FONTS = table.freeze({
	DISPLAY = Enum.Font.FredokaOne,
	UI = Enum.Font.GothamBold,
	BODY = Enum.Font.GothamMedium,
})

function UIThemeV3.addCorner(inst: Instance, radius: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

function UIThemeV3.addBorderStroke(inst: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or UIThemeV3.COLORS.INK
	s.Thickness = thickness or 2.5
	s.Transparency = transparency or 0
	s.Parent = inst
	return s
end

function UIThemeV3.addGradient(inst: Instance, topColor: Color3, botColor: Color3, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = rotation or 90
	g.Color = ColorSequence.new(topColor, botColor)
	g.Parent = inst
	return g
end

function UIThemeV3.addTopShine(parent: Instance, radius: number, zIndex: number?): Frame
	local shine = Instance.new("Frame")
	shine.Name = "TopShine"
	shine.Size = UDim2.new(1, -6, 0.16, 0)
	shine.Position = UDim2.new(0, 3, 0, 2)
	shine.BackgroundColor3 = UIThemeV3.COLORS.WHITE
	shine.BackgroundTransparency = 0.64
	shine.BorderSizePixel = 0
	shine.Active = false
	shine.ZIndex = (zIndex or 1)
	shine.Parent = parent
	UIThemeV3.addCorner(shine, math.max(4, radius - 3))
	return shine
end

function UIThemeV3.addSolidShadow(parent: Instance, radius: number, offsetY: number?, color: Color3?, zIndex: number?): Frame
	local sh = Instance.new("Frame")
	sh.Name = "SolidShadow"
	sh.Size = UDim2.fromScale(1, 1)
	sh.Position = UDim2.new(0, 0, 0, offsetY or 3)
	sh.BackgroundColor3 = color or UIThemeV3.COLORS.INK
	sh.BorderSizePixel = 0
	sh.Active = false
	sh.ZIndex = math.max(1, (zIndex or 2) - 1)
	sh.Parent = parent
	UIThemeV3.addCorner(sh, radius)
	return sh
end

----------------------------------------------------------------------
-- Voile translucide bloquant les clics 3D
----------------------------------------------------------------------

function UIThemeV3.createShadeBackdrop(
	parent: Instance,
	name: string,
	zIndex: number,
	onBackdropClick: (() -> ())?
): TextButton
	local shade = Instance.new("TextButton")
	shade.Name = name
	shade.Size = UDim2.fromScale(1, 1)
	shade.Position = UDim2.fromScale(0, 0)
	shade.BackgroundColor3 = UIThemeV3.COLORS.SHADE
	shade.BackgroundTransparency = 0.18
	shade.BorderSizePixel = 0
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.Active = true
	shade.Visible = false
	shade.ZIndex = zIndex
	shade.Parent = parent
	local fade = UIThemeV3.addGradient(shade, Color3.new(1, 1, 1), hex("659BDA"), 90)
	fade.Transparency = NumberSequence.new(0.19, 0.02)

	if onBackdropClick then
		shade.Activated:Connect(onBackdropClick)
	end
	return shade
end

----------------------------------------------------------------------
-- Grand titre blanc detoure bleu petrole (reserve aux titres courts & noms)
----------------------------------------------------------------------

function UIThemeV3.createOutlinedTitle(
	parent: Instance,
	text: string,
	textSize: number,
	position: UDim2,
	zIndex: number,
	name: string?
): (TextLabel, TextLabel)
	local shadow = Instance.new("TextLabel")
	shadow.Name = (name or "Title") .. "_Shadow"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.Position = UDim2.new(position.X.Scale, position.X.Offset, position.Y.Scale, position.Y.Offset + 3)
	shadow.Size = UDim2.new(0.76, 0, 0, textSize + 14)
	shadow.BackgroundTransparency = 1
	shadow.Font = UIThemeV3.FONTS.DISPLAY
	shadow.Text = text
	shadow.TextColor3 = UIThemeV3.COLORS.STROKE_TITLE
	shadow.TextSize = textSize
	shadow.ZIndex = zIndex
	shadow.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Name = name or "Title"
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = position
	lbl.Size = UDim2.new(0.76, 0, 0, textSize + 14)
	lbl.BackgroundTransparency = 1
	lbl.Font = UIThemeV3.FONTS.DISPLAY
	lbl.Text = text
	lbl.TextColor3 = UIThemeV3.COLORS.WHITE
	lbl.TextSize = textSize
	lbl.ZIndex = zIndex + 1
	lbl.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = UIThemeV3.COLORS.STROKE_TITLE
	stroke.Thickness = math.clamp(math.floor(textSize * 0.11), 2, 4)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = lbl

	return lbl, shadow
end

-- Le menu Roblox et le chat occupent le coin supérieur gauche, même sous une modale.
function UIThemeV3.layoutHeader(tabs: Frame, title: TextLabel, shadow: TextLabel, tabWidth: number)
	tabs.AnchorPoint = Vector2.new(1, 0)
	tabs.Position = UDim2.new(1, -70, 0, 6)
	tabs.Size = UDim2.fromOffset(tabWidth, 44)
	local left = 170
	local right = tabWidth + 82
	for _, label in { title, shadow } do
		label.Position = UDim2.new(0.5, (left - right) / 2, 0, if label == title then 28 else 31)
		label.Size = UDim2.new(1, -left - right, 0, 36)
		label.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 27
		limit.Parent = label
	end
end

function UIThemeV3.setOutlinedTitleText(lbl: TextLabel, shadow: TextLabel?, text: string)
	lbl.Text = text
	if shadow then
		shadow.Text = text
	end
end

----------------------------------------------------------------------
-- Bouton V3 (bord franc #19344A, ombre solide, reflet haut, enfoncement)
----------------------------------------------------------------------

export type V3ButtonOpts = {
	name: string?,
	text: string?,
	style: string?,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	textSize: number?,
	cornerRadius: number?,
	zIndex: number?,
	useDisplayFont: boolean?,
	onActivated: (() -> ())?,
}

export type V3ButtonHandle = {
	root: Frame,
	button: TextButton,
	label: TextLabel,
	setStyle: (style: string) -> (),
	setText: (text: string, money:boolean?) -> (),
	setEnabled: (enabled: boolean) -> (),
}

function UIThemeV3.outline(label: TextLabel, thickness: number, color: Color3?)
	label.Font = UIThemeV3.FONTS.DISPLAY
	label.TextColor3 = UIThemeV3.COLORS.WHITE
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UIThemeV3.COLORS.STROKE_TITLE
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	return stroke
end

local function finish(top: string, bottom: string, edge: string, ink: string)
	return {
		gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex(top)),
			ColorSequenceKeypoint.new(0.86, hex(bottom)),
			ColorSequenceKeypoint.new(0.88, hex(edge)),
			ColorSequenceKeypoint.new(1, hex(edge)),
		}),
		ink = hex(ink),
	}
end
local styles: { [string]: { gradient: ColorSequence, ink: Color3 } } = {
	cta = finish("A0FF55", "30D548", "139346", "095627"),
	gold = finish("FFEB62", "FFA12B", "D96816", "70370B"),
	blue = finish("57EFFF", "1DA7FF", "1560C1", "083A72"),
	berry = finish("FF90E9", "EE4BC0", "B32595", "75135C"),
	coral = finish("FF7974", "FF373C", "BC1A37", "8D1724"),
	notice = finish("3878AA", "215287", "10365F", "102F53"),
	ivory = finish("FFFFFF", "D6F1FF", "97CEE7", "123354"),
	disabled = finish("DFEAF0", "C3D7E5", "95B2CA", "405C75"),
}

function UIThemeV3.createButton(parent: Instance, opts: V3ButtonOpts): V3ButtonHandle
	local radius = opts.cornerRadius or 12
	local z = opts.zIndex or 10
	local style = opts.style or "ivory"

	local root = Instance.new("Frame")
	root.Name = opts.name or "V3Button"
	root.Size = opts.size
	root.Position = opts.position or UDim2.fromScale(0, 0)
	root.AnchorPoint = opts.anchorPoint or Vector2.new(0, 0)
	root.BackgroundTransparency = 1
	root.LayoutOrder = opts.layoutOrder or 0
	root.ZIndex = z
	root.Parent = parent

	-- Ombre solide basse
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.Size = UDim2.new(1, 0, 1, -2)
	shadow.Position = UDim2.new(0, 0, 0, 3)
	shadow.BackgroundColor3 = UIThemeV3.COLORS.INK
	shadow.BorderSizePixel = 0
	shadow.ZIndex = z
	shadow.Parent = root
	UIThemeV3.addCorner(shadow, radius)

	-- Face du bouton (s'enfonce de +2px au toucher/clic)
	local btn = Instance.new("TextButton")
	btn.Name = "Face"
	btn.Size = UDim2.new(1, 0, 1, -2)
	btn.Position = UDim2.new(0, 0, 0, 0)
	btn.BackgroundColor3 = UIThemeV3.COLORS.IVORY
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Active = true
	btn.ZIndex = z + 1
	btn.Parent = root
	UIThemeV3.addCorner(btn, radius)
	UIThemeV3.addBorderStroke(btn, UIThemeV3.COLORS.INK, 2.5, 0)

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Enabled = false
	grad.Parent = btn

	local shine = UIThemeV3.addTopShine(btn, radius, z + 2)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.new(1, -12, 1, 0)
	lbl.Position = UDim2.new(0, 6, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = UIThemeV3.FONTS.DISPLAY
	lbl.Text = opts.text or ""
	lbl.TextScaled = true
	local maxSize = Instance.new("UITextSizeConstraint")
	maxSize.MaxTextSize = if opts.text == "×" then 34 else (opts.textSize or 18) + 2
	maxSize.MinTextSize = 9
	maxSize.Parent = lbl
	lbl.TextColor3 = UIThemeV3.COLORS.INK
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.ZIndex = z + 3
	lbl.Parent = btn

	local stroke = UIThemeV3.outline(lbl, math.clamp((opts.textSize or 18) * 0.115, 1.5, 2.7))
	local enabled = style ~= "disabled"
	local function paint()
		local key = if enabled then style else "disabled"
		local palette = styles[key] or styles.ivory
		btn.Active = enabled
		btn.Selectable = enabled
		btn.BackgroundColor3 = UIThemeV3.COLORS.WHITE
		grad.Enabled = true
		grad.Color = palette.gradient
		shine.Visible = enabled
		stroke.Enabled = key ~= "ivory" and key ~= "disabled"
		stroke.Color = palette.ink
		lbl.TextColor3 = if stroke.Enabled then UIThemeV3.COLORS.WHITE else palette.ink
		if not enabled then
			btn.Position = UDim2.fromOffset(0, 0)
		end
	end
	paint()
	btn.MouseEnter:Connect(function()
		if enabled then
			btn.Position = UDim2.fromOffset(0, -1)
		end
	end)
	btn.MouseButton1Down:Connect(function()
		if enabled then
			btn.Position = UDim2.new(0, 0, 0, 2)
		end
	end)
	local function resetPress()
		btn.Position = UDim2.new(0, 0, 0, 0)
	end
	btn.MouseButton1Up:Connect(resetPress)
	btn.MouseLeave:Connect(resetPress)

	if opts.onActivated then
		btn.Activated:Connect(function()
			if enabled then
				opts.onActivated()
			end
		end)
	end

	local coin: Frame? = nil
	return {
		root = root,
		button = btn,
		label = lbl,
		setStyle = function(newStyle: string)
			if style == newStyle and enabled == (newStyle ~= "disabled") then
				return
			end
			style = newStyle
			enabled = newStyle ~= "disabled"
			paint()
		end,
		setText = function(newText: string,money:boolean?)
			lbl.Text = newText
			if money and not coin then
				coin = UIThemeV3.addCoin(lbl, 18, true)
			end
			if coin then
				coin.Visible = money == true
				local reserve = if money then 23 else 0
				lbl.Size = UDim2.new(1, -12 - reserve, 1, 0)
				lbl.Position = UDim2.fromOffset(6, 0)
			end
		end,
		setEnabled = function(isEnabled: boolean)
			if enabled == isEnabled then
				return
			end
			enabled = isEnabled
			paint()
		end,
	}
end

function UIThemeV3.createCloseButton(parent: Instance, onClose: () -> (), zIndex: number?): V3ButtonHandle
	local handle = UIThemeV3.createButton(parent, {
		name = "CloseButton",
		text = "×",
		style = "coral",
		size = UDim2.fromOffset(44, 44),
		position = UDim2.new(1, -14, 0, 10),
		anchorPoint = Vector2.new(1, 0),
		textSize = 26,
		cornerRadius = 11,
		zIndex = zIndex or 30,
		onActivated = onClose,
	})
	return handle
end

----------------------------------------------------------------------
-- Boite ivoire & pilules (maquette)
----------------------------------------------------------------------

function UIThemeV3.createCardBox(parent: Instance, opts: {
	name: string?,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	cornerRadius: number?,
	zIndex: number?,
	bgColor: Color3?,
}): Frame
	local radius = opts.cornerRadius or 14
	local z = opts.zIndex or 12

	local holder = Instance.new("Frame")
	holder.Name = opts.name or "V3Box"
	holder.Size = opts.size
	holder.Position = opts.position or UDim2.fromScale(0.5, 0.5)
	holder.AnchorPoint = opts.anchorPoint or Vector2.new(0.5, 0.5)
	holder.BackgroundColor3 = opts.bgColor or UIThemeV3.COLORS.IVORY_BOX
	holder.BorderSizePixel = 0
	holder.Active = true
	holder.ZIndex = z
	holder.Parent = parent
	UIThemeV3.addCorner(holder, radius)
	UIThemeV3.addBorderStroke(holder, UIThemeV3.COLORS.INK, 2.5, 0)
	local trim = UIThemeV3.addBorderStroke(holder, hex("56D5FF"), 3, 0)
	trim.BorderOffset = UDim.new(0, -3.0)

	return holder
end

function UIThemeV3.createPillTag(parent: Instance, opts: {
	name: string?,
	text: string,
	style: string?, -- "ivory" | "notice" | "plain"
	position: UDim2?,
	anchorPoint: Vector2?,
	textSize: number?,
	zIndex: number?,
	minWidth: number?,
}): (Frame, TextLabel)
	local C = UIThemeV3.COLORS
	local st = opts.style or "ivory"
	local z = opts.zIndex or 15

	local pill = Instance.new("Frame")
	pill.Name = opts.name or "V3Pill"
	pill.AnchorPoint = opts.anchorPoint or Vector2.new(0.5, 0.5)
	pill.Position = opts.position or UDim2.fromScale(0.5, 0.72)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(opts.minWidth or 84, 32)
	pill.BorderSizePixel = 0
	pill.ZIndex = z
	pill.Parent = parent

	if st == "notice" then
		pill.BackgroundTransparency = 1
	elseif st == "plain" then
		pill.BackgroundColor3 = C.WHITE
		pill.BackgroundTransparency = 0.28
		UIThemeV3.addCorner(pill, 8)
	else
		pill.BackgroundColor3 = C.IVORY
		pill.BackgroundTransparency = 0
		UIThemeV3.addCorner(pill, 11)
		UIThemeV3.addBorderStroke(pill, C.INK, 2.2, 0)
	end

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = pill

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Text"
	local align = Instance.new("UIListLayout", pill)
	align.FillDirection = Enum.FillDirection.Horizontal
	align.HorizontalAlignment = Enum.HorizontalAlignment.Center
	align.VerticalAlignment = Enum.VerticalAlignment.Center
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = UIThemeV3.FONTS.UI
	lbl.Text = opts.text
	lbl.TextSize = opts.textSize or 14
	lbl.TextColor3 = C.INK
	if st == "notice" then
		lbl.TextSize = math.max(16, lbl.TextSize)
		UIThemeV3.outline(lbl, 2.4)
	end
	lbl.ZIndex = z + 1
	lbl.Parent = pill

	return pill, lbl
end

----------------------------------------------------------------------
-- Fond rayonnant plein ecran (Eclosion / Hybride) — respecte reducedMotion
----------------------------------------------------------------------

function UIThemeV3.createRayburstBackground(
	parent: Instance,
	themeName: string,
	reducedMotion: boolean,
	zIndex: number?
): (Frame, RBXScriptConnection?)
	local C = UIThemeV3.COLORS
	local z = zIndex or 51

	local baseCol = C.SUN_DARK
	local rayCol = C.SUN_LIGHT
	local coreCol = C.SUN_CORE
	if themeName == "ice" or themeName == "Frozen" then
		baseCol, rayCol, coreCol = C.ICE_DARK, C.ICE_LIGHT, C.ICE_CORE
	elseif themeName == "electric" or themeName == "Electric" then
		baseCol, rayCol, coreCol = C.ELEC_DARK, C.ELEC_LIGHT, C.ELEC_CORE
	elseif themeName == "galaxy" or themeName == "Galaxy" then
		baseCol, rayCol, coreCol = C.GALAXY_DARK, C.GALAXY_LIGHT, C.GALAXY_CORE
	elseif themeName == "void" or themeName == "Void" then
		baseCol, rayCol, coreCol = C.VOID_DARK, C.VOID_LIGHT, C.VOID_CORE
	end

	local bg = Instance.new("Frame")
	bg.Name = "RayburstBackground"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = baseCol
	bg.BorderSizePixel = 0
	bg.ClipsDescendants = true
	bg.ZIndex = z
	bg.Parent = parent

	-- Roue de 12 rayons nets (style Planche.png)
	local wheel = Instance.new("Frame")
	wheel.Name = "RayWheel"
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.Position = UDim2.fromScale(0.5, 0.45)
	wheel.Size = UDim2.fromScale(1.9, 1.9)
	wheel.BackgroundTransparency = 1
	wheel.ZIndex = z + 1
	wheel.Parent = bg

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = wheel

	for i = 0, 11 do
		local ray = Instance.new("Frame")
		ray.Name = "Ray_" .. i
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.11, 1.4)
		ray.Rotation = i * 15
		ray.BackgroundColor3 = rayCol
		ray.BackgroundTransparency = 0.25
		ray.BorderSizePixel = 0
		ray.ZIndex = z + 1
		ray.Parent = wheel
	end

	-- Halo central lumineux derriere la creature
	local halo = Instance.new("Frame")
	halo.Name = "CenterHalo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.45)
	halo.Size = UDim2.fromScale(0.68, 0.68)
	halo.BackgroundColor3 = coreCol
	halo.BackgroundTransparency = 0.22
	halo.BorderSizePixel = 0
	halo.ZIndex = z + 2
	halo.Parent = bg
	local hAspect = Instance.new("UIAspectRatioConstraint")
	hAspect.AspectRatio = 1
	hAspect.Parent = halo
	UIThemeV3.addCorner(halo, 999)

	local conn: RBXScriptConnection? = nil
	if not reducedMotion then
		conn = RunService.RenderStepped:Connect(function(dt)
			if not wheel.Parent then
				if conn then
					conn:Disconnect()
				end
				return
			end
			wheel.Rotation = (wheel.Rotation + dt * 8) % 360
		end)
	end

	return bg, conn
end

----------------------------------------------------------------------
-- Pictogrammes vectoriels natifs (zero dependance emoji)
----------------------------------------------------------------------

local iconCells = {
	bag = 0,
	codex = 1,
	lab = 2,
	egg = 3,
	coin = 4,
	settings = 5,
	home = 6,
	lock = 7,
	weather_clear = 8,
	weather_storm = 9,
	weather_blizzard = 10,
	weather_boreal = 11,
}

local iconsReady, iconAtlas = pcall(function()
	local encoding = game:GetService("EncodingService")
	local packed = encoding:Base64Decode(buffer.fromstring(require(script.Parent:WaitForChild("HudIcons"))))
	local image = assert(game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(256, 192) }))
	image:WritePixelsBuffer(Vector2.zero, image.Size, encoding:DecompressBuffer(packed, Enum.CompressionAlgorithm.Zstd))
	return Content.fromObject(image)
end)

function UIThemeV3.createPictogram(parent: Instance, kind: string, sizePx: number, zIndex: number?): Frame
	local C = UIThemeV3.COLORS
	local z = zIndex or 12

	local box = Instance.new("Frame")
	box.Name = "Icon_" .. kind
	box.Size = UDim2.fromOffset(sizePx, sizePx)
	box.BackgroundTransparency = 1
	box.ZIndex = z
	box.Parent = parent

	local cell = iconCells[kind]
	if iconsReady and cell then
		local icon = Instance.new("ImageLabel")
		icon.Name = "Art"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(1.23, 1.23)
		icon.ImageContent = iconAtlas
		icon.ImageRectSize = Vector2.new(64, 64)
		icon.ImageRectOffset = Vector2.new(cell % 4, math.floor(cell / 4)) * 64
		icon.ZIndex = z + 1
		icon.Parent = box
		return box
	end

	if kind == "coin" then
		local disc = Instance.new("Frame")
		disc.AnchorPoint = Vector2.new(0.5, 0.5)
		disc.Position = UDim2.fromScale(0.5, 0.5)
		disc.Size = UDim2.fromScale(0.92, 0.92)
		disc.BackgroundColor3 = C.COIN_GOLD
		disc.BorderSizePixel = 0
		disc.ZIndex = z + 1
		disc.Parent = box
		UIThemeV3.addCorner(disc, 999)
		UIThemeV3.addBorderStroke(disc, C.COIN_BORDER, 2.2, 0)

		local shine = Instance.new("Frame")
		shine.Size = UDim2.fromScale(0.46, 0.24)
		shine.Position = UDim2.fromScale(0.24, 0.16)
		shine.BackgroundColor3 = C.COIN_SHINE
		shine.BorderSizePixel = 0
		shine.ZIndex = z + 2
		shine.Parent = disc
		UIThemeV3.addCorner(shine, 999)

	elseif kind == "bag" then
		-- Sac a dos stylise orange/jaune avec boucle blanche (fidele a Maquette.html)
		local handle = Instance.new("Frame")
		handle.AnchorPoint = Vector2.new(0.5, 0)
		handle.Position = UDim2.fromScale(0.5, 0.06)
		handle.Size = UDim2.fromScale(0.38, 0.28)
		handle.BackgroundColor3 = hex("#FFAA30")
		handle.BorderSizePixel = 0
		handle.ZIndex = z + 1
		handle.Parent = box
		UIThemeV3.addCorner(handle, 6)
		UIThemeV3.addBorderStroke(handle, C.INK, 1.8, 0)

		local body = Instance.new("Frame")
		body.AnchorPoint = Vector2.new(0.5, 1)
		body.Position = UDim2.fromScale(0.5, 0.94)
		body.Size = UDim2.fromScale(0.84, 0.72)
		body.BackgroundColor3 = hex("#FF7946")
		body.BorderSizePixel = 0
		body.ZIndex = z + 2
		body.Parent = box
		UIThemeV3.addCorner(body, 7)
		UIThemeV3.addBorderStroke(body, C.INK, 1.8, 0)

		local pocket = Instance.new("Frame")
		pocket.AnchorPoint = Vector2.new(0.5, 1)
		pocket.Position = UDim2.fromScale(0.5, 0.88)
		pocket.Size = UDim2.fromScale(0.64, 0.36)
		pocket.BackgroundColor3 = hex("#FFD250")
		pocket.BorderSizePixel = 0
		pocket.ZIndex = z + 3
		pocket.Parent = body
		UIThemeV3.addCorner(pocket, 4)
		UIThemeV3.addBorderStroke(pocket, C.INK, 1.4, 0)

		local buckle = Instance.new("Frame")
		buckle.AnchorPoint = Vector2.new(0.5, 0.5)
		buckle.Position = UDim2.fromScale(0.5, 0.42)
		buckle.Size = UDim2.fromScale(0.22, 0.22)
		buckle.BackgroundColor3 = C.WHITE
		buckle.BorderSizePixel = 0
		buckle.ZIndex = z + 4
		buckle.Parent = body
		UIThemeV3.addCorner(buckle, 3)
		UIThemeV3.addBorderStroke(buckle, C.INK, 1.4, 0)

	elseif kind == "codex" then
		-- Livre ouvert dore / pages ivoire (fidele a Maquette.html)
		local cover = Instance.new("Frame")
		cover.AnchorPoint = Vector2.new(0.5, 0.5)
		cover.Position = UDim2.fromScale(0.5, 0.56)
		cover.Size = UDim2.fromScale(0.88, 0.66)
		cover.BackgroundColor3 = hex("#FFB628")
		cover.BorderSizePixel = 0
		cover.ZIndex = z + 1
		cover.Parent = box
		UIThemeV3.addCorner(cover, 4)
		UIThemeV3.addBorderStroke(cover, C.INK, 1.8, 0)

		for _, sx in ipairs({ 0.27, 0.73 }) do
			local page = Instance.new("Frame")
			page.AnchorPoint = Vector2.new(0.5, 0.5)
			page.Position = UDim2.fromScale(sx, 0.44)
			page.Size = UDim2.fromScale(0.42, 0.68)
			page.BackgroundColor3 = hex("#FFF8D5")
			page.BorderSizePixel = 0
			page.ZIndex = z + 2
			page.Parent = box
			UIThemeV3.addCorner(page, 3)
			UIThemeV3.addBorderStroke(page, C.INK, 1.6, 0)
		end

	elseif kind == "lock" then
		local shackle = Instance.new("Frame")
		shackle.AnchorPoint = Vector2.new(0.5, 0)
		shackle.Position = UDim2.fromScale(0.5, 0.1)
		shackle.Size = UDim2.fromScale(0.46, 0.42)
		shackle.BackgroundTransparency = 1
		shackle.ZIndex = z + 1
		shackle.Parent = box
		UIThemeV3.addCorner(shackle, 999)
		UIThemeV3.addBorderStroke(shackle, C.INK, 2.2, 0)

		local lockBody = Instance.new("Frame")
		lockBody.AnchorPoint = Vector2.new(0.5, 1)
		lockBody.Position = UDim2.fromScale(0.5, 0.92)
		lockBody.Size = UDim2.fromScale(0.74, 0.54)
		lockBody.BackgroundColor3 = C.CTA_BOT
		lockBody.BorderSizePixel = 0
		lockBody.ZIndex = z + 2
		lockBody.Parent = box
		UIThemeV3.addCorner(lockBody, 4)
		UIThemeV3.addBorderStroke(lockBody, C.INK, 1.8, 0)

	elseif kind == "weather_storm" or kind == "spark" then
		local topBolt = Instance.new("Frame")
		topBolt.AnchorPoint = Vector2.new(0.5, 0.5)
		topBolt.Position = UDim2.fromScale(0.54, 0.34)
		topBolt.Size = UDim2.fromScale(0.28, 0.48)
		topBolt.Rotation = 22
		topBolt.BackgroundColor3 = hex("#FFE14D")
		topBolt.BorderSizePixel = 0
		topBolt.ZIndex = z + 2
		topBolt.Parent = box
		UIThemeV3.addBorderStroke(topBolt, C.INK, 1.4, 0)

		local botBolt = Instance.new("Frame")
		botBolt.AnchorPoint = Vector2.new(0.5, 0.5)
		botBolt.Position = UDim2.fromScale(0.46, 0.66)
		botBolt.Size = UDim2.fromScale(0.26, 0.48)
		botBolt.Rotation = 22
		botBolt.BackgroundColor3 = hex("#FFE14D")
		botBolt.BorderSizePixel = 0
		botBolt.ZIndex = z + 1
		botBolt.Parent = box
		UIThemeV3.addBorderStroke(botBolt, C.INK, 1.4, 0)

	elseif kind == "weather_blizzard" then
		for _, rot in ipairs({ 0, 60, 120 }) do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = UDim2.fromScale(0.84, 0.16)
			bar.Rotation = rot
			bar.BackgroundColor3 = C.WHITE
			bar.BorderSizePixel = 0
			bar.ZIndex = z + 1
			bar.Parent = box
			UIThemeV3.addCorner(bar, 3)
			UIThemeV3.addBorderStroke(bar, C.INK, 1.2, 0)
		end

	elseif kind == "weather_boreal" then
		local orb = Instance.new("Frame")
		orb.AnchorPoint = Vector2.new(0.5, 0.5)
		orb.Position = UDim2.fromScale(0.5, 0.5)
		orb.Size = UDim2.fromScale(0.76, 0.76)
		orb.BackgroundColor3 = hex("#A66BFF")
		orb.BorderSizePixel = 0
		orb.ZIndex = z + 1
		orb.Parent = box
		UIThemeV3.addCorner(orb, 999)
		UIThemeV3.addBorderStroke(orb, C.INK, 1.6, 0)
		local star = Instance.new("Frame")
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.fromScale(0.5, 0.5)
		star.Size = UDim2.fromScale(0.36, 0.36)
		star.Rotation = 45
		star.BackgroundColor3 = C.CTA_TOP
		star.BorderSizePixel = 0
		star.ZIndex = z + 2
		star.Parent = orb

	elseif kind == "weather_clear" then
		local sun = Instance.new("Frame")
		sun.AnchorPoint = Vector2.new(0.5, 0.5)
		sun.Position = UDim2.fromScale(0.5, 0.5)
		sun.Size = UDim2.fromScale(0.74, 0.74)
		sun.BackgroundColor3 = hex("#FFD644")
		sun.BorderSizePixel = 0
		sun.ZIndex = z + 1
		sun.Parent = box
		UIThemeV3.addCorner(sun, 999)
		UIThemeV3.addBorderStroke(sun, C.INK, 1.6, 0)

	elseif kind == "home" then
		local roof = Instance.new("Frame")
		roof.AnchorPoint = Vector2.new(0.5, 0.5)
		roof.Position = UDim2.fromScale(0.5, 0.36)
		roof.Size = UDim2.fromScale(0.54, 0.54)
		roof.Rotation = 45
		roof.BackgroundColor3 = C.CLOSE_CORAL
		roof.BorderSizePixel = 0
		roof.ZIndex = z + 1
		roof.Parent = box
		UIThemeV3.addCorner(roof, 3)
		UIThemeV3.addBorderStroke(roof, C.INK, 1.6, 0)

		local wall = Instance.new("Frame")
		wall.AnchorPoint = Vector2.new(0.5, 1)
		wall.Position = UDim2.fromScale(0.5, 0.92)
		wall.Size = UDim2.fromScale(0.68, 0.52)
		wall.BackgroundColor3 = C.IVORY
		wall.BorderSizePixel = 0
		wall.ZIndex = z + 2
		wall.Parent = box
		UIThemeV3.addCorner(wall, 3)
		UIThemeV3.addBorderStroke(wall, C.INK, 1.6, 0)

	elseif kind == "lab" then
		local neck = Instance.new("Frame")
		neck.AnchorPoint = Vector2.new(0.5, 0)
		neck.Position = UDim2.fromScale(0.5, 0.1)
		neck.Size = UDim2.fromScale(0.28, 0.34)
		neck.BackgroundColor3 = C.IVORY
		neck.BorderSizePixel = 0
		neck.ZIndex = z + 1
		neck.Parent = box
		UIThemeV3.addBorderStroke(neck, C.INK, 1.6, 0)

		local bulb = Instance.new("Frame")
		bulb.AnchorPoint = Vector2.new(0.5, 1)
		bulb.Position = UDim2.fromScale(0.5, 0.92)
		bulb.Size = UDim2.fromScale(0.76, 0.62)
		bulb.BackgroundColor3 = C.BLUE_BTN
		bulb.BorderSizePixel = 0
		bulb.ZIndex = z + 2
		bulb.Parent = box
		UIThemeV3.addCorner(bulb, 999)
		UIThemeV3.addBorderStroke(bulb, C.INK, 1.6, 0)

	elseif kind == "egg" then
		local shell = Instance.new("Frame")
		shell.AnchorPoint = Vector2.new(0.5, 0.5)
		shell.Position = UDim2.fromScale(0.5, 0.5)
		shell.Size = UDim2.fromScale(0.68, 0.86)
		shell.BackgroundColor3 = C.IVORY
		shell.BorderSizePixel = 0
		shell.ZIndex = z + 1
		shell.Parent = box
		UIThemeV3.addCorner(shell, 999)
		UIThemeV3.addBorderStroke(shell, C.INK, 1.8, 0)
		local spot = Instance.new("Frame")
		spot.Position = UDim2.fromScale(0.45, 0.25)
		spot.Size = UDim2.fromScale(0.28, 0.24)
		spot.BackgroundColor3 = hex("#59D374")
		spot.BorderSizePixel = 0
		spot.ZIndex = z + 2
		spot.Parent = shell
		UIThemeV3.addCorner(spot, 999)

	else
		-- "settings" : 3 curseurs propres (zero emoji)
		for i, ry in ipairs({ 0.25, 0.5, 0.75 }) do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, ry)
			bar.Size = UDim2.fromScale(0.74, 0.14)
			bar.BackgroundColor3 = C.INK
			bar.BorderSizePixel = 0
			bar.ZIndex = z + 1
			bar.Parent = box
			UIThemeV3.addCorner(bar, 999)

			local knob = Instance.new("Frame")
			knob.AnchorPoint = Vector2.new(0.5, 0.5)
			knob.Position = UDim2.fromScale(if i == 2 then 0.68 else 0.34, ry)
			knob.Size = UDim2.fromScale(0.26, 0.26)
			knob.BackgroundColor3 = C.CTA_BOT
			knob.BorderSizePixel = 0
			knob.ZIndex = z + 2
			knob.Parent = box
			UIThemeV3.addCorner(knob, 999)
			UIThemeV3.addBorderStroke(knob, C.INK, 1.4, 0)
		end
	end

	return box
end

function UIThemeV3.addCoin(label: TextLabel, size: number, after: boolean?): Frame
	local coin = UIThemeV3.createPictogram(label, "coin", size, label.ZIndex + 1)
	coin.AnchorPoint = Vector2.new(if after then 0 else 1, 0.5)
	local function position()
		local width = label.TextBounds.X
		coin.Position = UDim2.new(0.5, (math.floor(width / 2) + 4) * (if after then 1 else -1), 0.5, 0)
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(position)
	position()
	return coin
end

return table.freeze(UIThemeV3)
