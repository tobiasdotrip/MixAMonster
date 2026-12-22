local EggShell = require(script.Parent:WaitForChild("EggShell"))
local RunService = game:GetService("RunService")
local sprite = require(script.Parent:WaitForChild("RevealSprites"))
local playAudio = require(script.Parent:WaitForChild("RevealAudio"))

local RevealFX = {}
local palettes = {
	Hatch = { "177DA0", "45C8B3", "FFDA66", "FFFAD5" },
	Fusion = { "153B90", "1398DA", "48FFFD", "FFD573" },
	Golden = { "9D3416", "F69417", "FFDE36", "FFFFC3" },
	Frozen = { "153284", "2085CB", "73FFFF", "F2FEFF" },
	Electric = { "100E50", "1535A1", "18DEFF", "FFF331" },
	Galaxy = { "180A45", "682AAB", "FF6DCD", "65F6FF" },
	Void = { "040117", "210D4D", "A149FF", "FF994D" },
}
local scale, sin, cos, pi = UDim2.fromScale, math.sin, math.cos, math.pi
local white = Color3.new(1, 1, 1)
local function unit(x)
	return math.clamp(x, 0, 1)
end
local function smooth(x)
	x = unit(x)
	return x * x * (3 - 2 * x)
end
local function draw(o, x, y, w, h, angle, alpha)
	o.Visible = alpha > 0.004
	if not o.Visible then
		return
	end
	o.Size = scale(w, h)
	o.Position = scale(0.5 + x, 0.5 + y)
	o.Rotation = angle
	o.ImageTransparency = 1 - unit(alpha)
end

local function strand(parent, color, count)
	local links = {}
	for i = 1, count do
		local edge = Instance.new("Frame")
		edge.Name = "Arc"
		edge.BackgroundColor3 = color
		edge.AnchorPoint = Vector2.new(0.5, 0.5)
		edge.BorderSizePixel = 0
		edge.ZIndex = if color == white then 10 else 7
		edge.Parent = parent
		links[i] = edge
	end
	return function(points, width, alpha)
		for i, edge in links do
			local a, b = points[i], points[i + 1]
			local delta = b - a
			edge.Visible = alpha > 0
			edge.Position = scale(0.5 + (a.X + b.X) / 2, 0.5 + (a.Y + b.Y) / 2)
			edge.Rotation = math.deg(math.atan2(delta.Y, delta.X))
			edge.Size = scale(delta.Magnitude + width * 0.55, width)
			edge.BackgroundTransparency = 1 - unit(alpha)
		end
	end
end

local function lightning(stage, tint)
	local bolts = {}
	for i = 1, 5 do
		local glow, core = strand(stage, tint, 7), strand(stage, white, 7)
		bolts[i] = function(age, energy)
			local a = i * 2 * pi / 5 + 0.24 * sin(i * 7 + math.floor(age * 9))
			local axis = Vector2.new(cos(a), sin(a))
			local normal = Vector2.new(-axis.Y, axis.X)
			local points = {}
			for j = 0, 7 do
				local offset = sin(j * 4.4 + i * 21 + math.floor(age * 13)) * 0.038
				points[j + 1] = axis * (0.17 + j * (0.036 + energy * 0.029)) + normal * offset
			end
			glow(points, 0.015, 0.65 * energy)
			core(points, 0.005, energy)
		end
	end
	return bolts
end

local function eclipse(stage, tint, accent)
	local corona = sprite(stage, "Corona", tint, 4)
	local rim = sprite(stage, "Ring", white, 5)
	local shadow = Instance.new("Frame")
	shadow.Name = "Horizon"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.BackgroundColor3 = Color3.fromHex("070118")
	shadow.BorderSizePixel = 0
	shadow.Position = scale(0.5, 0.5)
	shadow.ZIndex = 5
	shadow.Parent = stage
	Instance.new("UICorner", shadow).CornerRadius = UDim.new(1, 0)
	local disk = sprite(stage, "Corona", accent, 6)
	local rail = sprite(stage, "Ring", white, 6)
	local flare = sprite(stage, "Glow", accent, 7)
	return function(t, d, power)
		local angle = -14 + 3 * sin(t)
		shadow.Size = scale(d * 0.974, d * 0.974)
		draw(corona, 0, 0, d * 1.83, d * 1.83, t * 45, 1)
		draw(rim, 0, 0, d * 1.18, d * 1.18, 0, 0.96)
		draw(disk, 0, 0, d * 3.94, d * 0.72, angle, power)
		draw(rail, 0, 0, d * 2.53, d * 0.34, angle, power * 0.94)
		local a = t * 3.2
		draw(flare, d * cos(a), d * (sin(a) * 0.14 - 0.25 * cos(a)), 0.34, 0.095, angle, power)
	end
end

local function orbit(p, side)
	local a = pi * smooth((p - 0.1) / 0.82)
	local r = side * (0.32 + 0.065 * sin(pi * p)) * (1 - smooth((p - 0.55) / 0.38))
	return r * cos(a), r * sin(a) * 0.39
end

local function constellation(stage, accent)
	for _, side in { -1, 1 } do
		local path = {}
		for i = 1, 6 do
			local x = side * (0.29 + 0.083 * i)
			local y = 0.09 * sin(2.1 * i) + side * 0.13
			path[i] = Vector2.new(x, y)
			draw(sprite(stage, "Star", white, 6), x, y, 0.04, 0.06, 12, 0.86)
		end
		local connect = strand(stage, accent, 5)
		connect(path, 0.003, 0.54)
	end
end

function RevealFX.sequence(stage, theme, hit, actors, present, fusion, short)
	local colors = palettes[theme]
	local dark, mid, tint, accent =
		Color3.fromHex(colors[1]), Color3.fromHex(colors[2]), Color3.fromHex(colors[3]), Color3.fromHex(colors[4])
	local void, galaxy = theme == "Void", theme == "Galaxy"
	local ice, gold = theme == "Frozen", theme == "Golden"
	local backdrop = stage.Parent
	backdrop.BackgroundColor3 = dark
	local nebula = sprite(stage, "Glow", mid, 1)
	local glow = sprite(stage, "Glow", tint, 2)
	local rays = sprite(stage, "Rays", accent, 3)
	local halo = sprite(stage, "Ring", tint, 4)
	local hole = void and eclipse(stage, tint, accent)
	local bolts = theme == "Electric" and lightning(stage, accent)
	local shock = sprite(stage, "Ring", white, 13)
	local flash = sprite(stage, "Glow", white, 14)
	local glint = sprite(stage, "Glow", accent, 14)
	if galaxy then
		constellation(stage, accent)
	end
	local crystals = {}
	if ice then
		for i = 1, 12 do
			crystals[i] = sprite(stage, "Shard", if i % 3 == 0 then white else tint, 5)
		end
	end
	local stars = {}
	local rng = Random.new(174)
	for i = 1, if void or galaxy then 74 else 36 do
		local x, y = rng:NextNumber(-1.18, 1.18), rng:NextNumber(-0.56, 0.56)
		local s = if i % 5 == 0 then rng:NextNumber(0.028, 0.079) else rng:NextNumber(0.004, 0.015)
		local star = sprite(stage, if i % 5 == 0 then "Star" else "Glow", if i % 3 == 0 then accent else white, 3)
		draw(star, x, y, s, s * 1.22, 0, rng:NextNumber(0.35, 0.95))
		if i % 5 == 0 then
			table.insert(stars, star)
		end
	end
	local sparks = {}
	local count = if short then 0 elseif hit > 1.3 then 36 else 24
	for i = 1, count do
		local color = if i % 3 == 0 then tint elseif i % 3 == 1 then accent else white
		local kind = if ice or (not fusion and i % 3 == 0) then "Shard" elseif i % 2 == 0 then "Star" else "Glow"
		sparks[i] = sprite(stage, kind, color, if i % 3 == 0 then 12 else 7)
	end
	local rings = {}
	if galaxy or gold or ice then
		for i = 1, 3 do
			rings[i] = sprite(stage, "Ring", if i == 2 then white else accent, 4)
		end
	end
	local split = if not fusion and not short then EggShell.bind(actors[1], tint) else nil
	local trails = {}
	if fusion and not short then
		for i = 1, 2 do
			trails[i] = {}
			for j = 1, 12 do
				trails[i][j] = sprite(stage, "Glow", if i == 1 then tint else accent, 8)
			end
		end
	end
	local result
	local function render(t)
		local age = t - hit
		local p = if hit > 0 then unit(t / hit) else 1
		local collapse = if void and not short then smooth((age + 0.53) / 0.32) * (1 - smooth(age / 0.18)) else 0
		local power = 1 - collapse
		local burst = if short then 0 else math.max(0, 1 - math.abs(age) / 0.48) ^ 2
		local d = (0.46 + 0.022 * sin(2 * t) + 0.13 * burst) * (1 - 0.94 * collapse)
		draw(nebula, 0, 0, 2.95, 1.94, -18, power)
		draw(glow, 0, 0, 1.48, 1.4, 0, power * (if hole then 0.65 else 0.92))
		draw(rays, 0, 0, 2.5, 2.5, t * 7, power * (if void or galaxy then 0.23 elseif gold then 0.82 else 0.46))
		draw(halo, 0, 0, d * 1.3, d * 1.3, 0, if hole then 0 else 0.36 + burst)
		if hole then
			hole(t, d, power)
		end
		for i, star in stars do
			star.ImageTransparency = 1 - power * (0.57 + 0.42 * sin(i * 7 + t * 3))
		end
		for i, ring in rings do
			local angle = if galaxy then 55 * i + 12 * t elseif ice then 60 * i else 0
			local w = 0.64 + i * 0.106 + 0.12 * burst
			draw(ring, 0, 0, w, if gold then w else 0.26 + 0.07 * sin(i + t), angle, 0.54 - i * 0.09)
		end
		for i, o in crystals do
			local a = (i - 0.5) * pi / 6
			local r = 0.32 + 0.048 * sin(3 * i + t) + 0.085 * burst
			draw(o, r * cos(a), r * sin(a) * 0.84, 0.076, 0.21 + 0.06 * sin(i + t), math.deg(a) + 90, 0.72)
		end
		if bolts then
			for i, bolt in bolts do
				bolt(age, if short then 0.46 else unit(0.37 + 0.7 * burst + 0.45 * math.max(0, sin(age * 15 + i)) ^ 6))
			end
		end
		local breakAt = math.min(hit * 0.32, if void then 0.68 else 0.31)
		local fly = unit((age + breakAt) / (if void then 0.45 else breakAt + 0.14))
		if split and age < 0.15 then
			local crack = 0.46 * smooth((p - 0.22) / 0.07) + 0.54 * smooth((p - 0.46) / 0.085)
			split(crack, fly ^ 1.6)
			local w = 0.48 + 0.04 * p + fly * 0.62
			local rock = sin(p * p * 36) * sin(p * pi) * (1 - smooth((p - 0.51) / 0.22))
			draw(actors[1], 0, -0.025 * math.abs(rock), w, w, rock * 11, 1 - smooth((fly - 0.57) / 0.43))
			actors[1].CurrentCamera.FieldOfView =
				math.deg(2 * math.atan(math.tan(math.rad(16)) * w / (0.48 + 0.04 * p)))
		end
		if age < 0 then
			local squeeze = 1 - smooth((p - 0.72) / 0.24)
			if fusion then
				for i, actor in actors do
					local side = i * 2 - 3
					local x, y = orbit(p, side)
					draw(actor, x, y, 0.39 * squeeze, 0.39 * squeeze, side * sin(p * pi * 2) * 14, 1)
					if trails[i] then
						for j, trail in trails[i] do
							local tx, ty = orbit(math.max(0, p - j * 0.012), side)
							local w = (0.25 - j * 0.014) * squeeze
							draw(trail, tx, ty, w, w, 0, 0.92 - j * 0.07)
						end
					end
				end
			elseif not split then
				local w = 0.47 * squeeze
				draw(actors[1], 0, 0, w, w, sin(p * p * 36) * sin(p * pi) * 11, 1)
			end
		elseif not result then
			if not split then
				for _, actor in actors do
					actor:Destroy()
				end
			end
			for _, trail in trails do
				for _, o in trail do
					o:Destroy()
				end
			end
			result = present()
		end
		if split and age >= 0.15 then
			actors[1]:Destroy()
			split = nil
		end
		if result then
			local size = if short then 0.5 else 0.5 * (1 - 0.74 * math.exp(-9 * age) * cos(14 * age))
			result.Size = scale(size, size)
		end
		local wave = 1 - (1 - unit(age / 0.68)) ^ 3
		draw(shock, 0, 0, wave * 1.94, wave * 1.94, 0, if short or age < 0 then 0 else (1 - wave) ^ 0.45)
		local light = if age < 0 then burst * smooth((age + 0.09) / 0.09) else burst
		draw(flash, 0, 0, 0.84, 0.84, 0, light * power * 0.84)
		draw(glint, 0, 0, 2.4, 0.09, -8, light * power)
		for i, o in sparks do
			local phase = (i * 0.618) % 1
			local v = if age < 0 then (phase + p * 1.6) % 1 else unit(age / (0.58 + phase * 0.74))
			local r = if age < 0
				then (0.18 + 0.75 * (1 - v) ^ 2) * power
				else 0.09 + (0.29 + phase * 0.49) * (1 - (1 - v) ^ 3)
			local a = i * 2 * pi / count + (if age < 0 then p * 1.8 else 1.8 + 0.23 * v)
			if void or galaxy then
				a += r * 2.3
			end
			local s = 0.022 + phase * 0.05
			local alpha = if age < 0 then power * sin(v * pi) else 1 - smooth((v - 0.38) / 0.62)

			local fall = if age >= 0 and not fusion then v * v * 0.25 else 0
			local streak = age < 0 or (age < 0.24 and not ice)
			draw(
				o,
				cos(a) * r,
				sin(a) * r + fall,
				s * (if streak then 0.24 else 0.82),
				s * (if streak then 2.15 else 1.28),
				math.deg(a) + 90 + (if ice then 0 else 70 * v),
				alpha
			)
		end
	end
	return render
end

function RevealFX.play(stage, theme, hit, actors, present, fusion, short)
	local render = RevealFX.sequence(stage, theme, hit, actors, present, fusion, short)
	local mix = playAudio(theme, fusion, hit, short)
	render(0)
	local connection
	if not short or hit > 0 then
		local start = os.clock()
		connection = RunService.RenderStepped:Connect(function()
			local elapsed = os.clock() - start
			render(elapsed)
			if elapsed >= hit + 1.35 or (short and elapsed >= hit) then
				connection:Disconnect()
			end
		end)
	end
	return function()
		if connection then
			connection:Disconnect()
		end
		mix:Destroy()
	end
end

return RevealFX
