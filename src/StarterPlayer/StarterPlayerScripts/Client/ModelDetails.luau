--!strict
local function oval(parent: Model, name: string, frame: CFrame, size: Vector3, color: Color3, glow: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.CFrame = frame
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Anchored = true
	local sphere = Instance.new("SpecialMesh")
	sphere.MeshType = Enum.MeshType.Sphere
	sphere.Parent = p
	p.Parent = parent
	return p
end

local function meadow(model: Model, root: CFrame)
	for i = 0, 11 do
		local leaf = root * CFrame.Angles(0, i * math.pi / 6, 0) * CFrame.new(0, 0.51, -0.91)
		oval(
			model,
			"Leaf",
			leaf * CFrame.Angles(-0.49, 0, 0.45),
			Vector3.new(0.66, 1.04, 0.22),
			Color3.fromHex(if i % 2 == 0 then "45BE79" else "96DD49")
		)
	end
	for i = 0, 8 do
		local angle = i * 2.39
		local y = 1.26 + 0.58 * math.sin(1.34 * i)
		local radius = 1.1 * math.sqrt(1 - ((y - 1.11) / 1.32) ^ 2)
		local cf = root * CFrame.Angles(0, angle, 0) * CFrame.new(0, y, -radius) * CFrame.Angles((y - 1.11) * 0.7, 0, 0)
		oval(model, "Spot", cf, Vector3.new(0.3, 0.32, 0.13), Color3.fromHex(if i % 2 == 0 then "79DF99" else "FFBF45"))
	end
	local bloom = root * CFrame.new(0, 1.19, -1.13)
	for i = 1, 5 do
		oval(
			model,
			"Petal",
			bloom * CFrame.Angles(0, 0, i * 2 * math.pi / 5) * CFrame.new(0, 0.25, 0),
			Vector3.new(0.36, 0.56, 0.19),
			Color3.fromHex("FF9460")
		)
	end
	oval(
		model,
		"Pollen",
		bloom * CFrame.new(0, 0, -0.12),
		Vector3.new(0.39, 0.39, 0.21),
		Color3.fromHex("FFDC4C"),
		true
	)
end

local function abyss(model: Model, root: CFrame)
	local ring = root * CFrame.new(0, 1.08, 0) * CFrame.Angles(0, 0, 0.32)
	for i = 1, 18 do
		local cf = ring * CFrame.Angles(0, i * math.pi / 9, 0) * CFrame.new(0, 0, 1.46)
		oval(
			model,
			"Stardust",
			cf,
			Vector3.new(0.72, 0.085, 0.12),
			Color3.fromHex(if i % 2 == 0 then "70EEFF" else "9CABFF"),
			true
		)
	end
end

local function flame(model: Model, root: CFrame, h: number)
	local s = h / 4.25
	local base = root * CFrame.new(0, 0.93 * h, -0.145 * h)
	for _, side in { -1, 1 } do
		local leaf = base * CFrame.new(0.32 * side * s, 0, 0) * CFrame.Angles(0, 0, -side * 1.04)
		oval(model, "Sprig", leaf, Vector3.new(0.29, 0.86, 0.28) * s, Color3.fromHex("73D550"))
	end
	oval(model, "Ember", base * CFrame.new(0, 0.27 * s, 0), Vector3.new(0.56, 0.82, 0.46) * s, Color3.fromHex("FF5519"))
	oval(
		model,
		"Ember",
		base * CFrame.new(0.13 * s, 0.52 * s, 0) * CFrame.Angles(0, 0, -0.42),
		Vector3.new(0.32, 0.72, 0.31) * s,
		Color3.fromHex("FF8126")
	)
	oval(
		model,
		"EmberCore",
		base * CFrame.new(0, 0.19 * s, -0.18 * s),
		Vector3.new(0.31, 0.53, 0.22) * s,
		Color3.fromHex("FFEA76"),
		true
	)
end

return function(model: Model, id: string, root: CFrame, bounds: Vector3)
	if id == "egg_meadow" then
		meadow(model, root)
	elseif id == "egg_abyss" then
		abyss(model, root)
	elseif id == "pinflamme" then
		flame(model, root, bounds.Y)
	elseif id == "lumelle" then
		local pearl = root * CFrame.new(0, bounds.Y * 0.326, -bounds.Z * 0.42)
		oval(model, "MoonPearl", pearl, Vector3.one * bounds.Y * 0.15, Color3.fromHex("FFCF54"))
		oval(
			model,
			"MoonGlint",
			pearl * CFrame.new(0.028 * bounds.Y, 0.034 * bounds.Y, -0.058 * bounds.Y),
			Vector3.one * bounds.Y * 0.038,
			Color3.fromHex("FFFFF2"),
			true
		)
	end
end
