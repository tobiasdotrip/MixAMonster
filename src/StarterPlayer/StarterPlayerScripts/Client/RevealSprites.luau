--!strict
local assets = game:GetService("AssetService")
local textures: { [string]: Content } = {}
local abs, sqrt, sin, exp = math.abs, math.sqrt, math.sin, math.exp

-- Masques partagés par toutes les révélations, calculés une seule fois.
local function mask(name: string, n: number, sample: (number, number, number) -> number)
	local img = assert(assets:CreateEditableImage({ Size = Vector2.new(n, n) }))
	local data = buffer.create(n * n * 4)
	for row = 0, n - 1 do
		local y = (2 * row + 1) / n - 1
		for col = 0, n - 1 do
			local x = (2 * col + 1) / n - 1
			local a = math.clamp(sample(x, y, sqrt(x * x + y * y)), 0, 1)
			buffer.writeu32(data, 4 * (row * n + col), 0xffffff + math.floor(255 * a + 0.5) * 0x1000000)
		end
	end
	img:WritePixelsBuffer(Vector2.zero, img.Size, data)
	textures[name] = Content.fromObject(img)
end

task.defer(function()
	pcall(function()
		mask("Glow", 96, function(_, _, r)
			return math.max(0, 1 - r * r) ^ 4
		end)
		mask("Star", 64, function(x, y, r)
			return 2.8 * math.max(0, 1 - r - 8 * abs(x * y)) ^ 1.45 + 0.3 * exp(-7 * r * r)
		end)
		mask("Shard", 64, function(x, y)
			if abs(x) * 1.6 + abs(y) > 0.96 then
				return 0
			end
			return if x < 0 then (if y < x then 1 else 0.72) else (if y < x then 0.5 else 0.9)
		end)
		mask("Ring", 256, function(_, _, r)
			local d = abs(r - 0.85)
			return 0.92 * exp(-13500 * d * d) + 0.4 * exp(-420 * d * d)
		end)
		task.wait()
		mask("Rays", 256, function(x, y, r)
			local a = math.atan2(y, x)
			return math.max(0, 1 - r) ^ 1.8
				* (0.36 + 0.52 * math.max(0, sin(a * 17 + 2 * sin(5 * a))) ^ 6 + 0.4 * math.max(0, sin(a * 41)) ^ 20)
		end)
		mask("Corona", 320, function(x, y, r)
			if r < 0.44 or r > 1 then
				return 0
			end
			local a = math.atan2(y, x)
			local d = abs(r - 0.55)
			local plasma = sin(180 * r + 3 * sin(a * 8 + 27 * r) + sin(15 * a)) + sin(370 * r + sin(28 * a))
			local curl = math.noise(x * 6, y * 6, r * 29) + 0.5 * math.noise(x * 18, y * 18, r * 61)
			return exp(-d * 11) * (0.65 + 0.18 * plasma + curl + 0.24 * sin(a * 3 + 30 * r)) + exp(-d * 145)
		end)
	end)
end)

return function(parent: Instance, kind: string, tint: Color3, z: number)
	local node = Instance.new("ImageLabel")
	node.Name = kind
	node.BackgroundTransparency = 1
	node.AnchorPoint = Vector2.new(0.5, 0.5)
	node.ImageColor3 = tint
	node.ZIndex = z
	local texture = textures[kind]
	if texture then
		node.ImageContent = texture
	elseif kind == "Star" or kind == "Glow" then
		node.Image = "rbxasset://textures/particles/sparkles_main.dds"
	elseif kind == "Shard" then
		node.Image = "rbxasset://textures/particles/sparkles_main.dds"
	else
		node.Image = "rbxasset://textures/particles/smoke_main.dds"
	end
	node.Parent = parent
	return node
end
