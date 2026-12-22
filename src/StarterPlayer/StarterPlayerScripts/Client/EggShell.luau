local AssetService = game:GetService("AssetService")
local EggShell = {}
local shells = {}

-- Les facettes se séparent le long des arêtes du maillage original.
local axes = {
	Vector3.new(0.06, 1, -0.05),
	Vector3.new(-0.15, -1, 0.12),
	Vector3.new(0.65, 0.19, 0.86),
	Vector3.new(-0.48, -0.09, 0.93),
	Vector3.new(1, -0.21, -0.21),
	Vector3.new(-1, 0.17, 0.03),
	Vector3.new(0.28, 0.15, -0.96),
	Vector3.new(-0.61, -0.12, -0.75),
}
local function region(p)
	if p.Y > 0.21 + 0.037 * math.sin(p.X * 18) then
		return 1
	end
	if p.Y < -0.29 + 0.025 * math.sin(p.Z * 18) then
		return 2
	end
	p += Vector3.new(
		0.048 * math.sin(14 * p.Y + 3 * p.Z),
		0.041 * math.sin(19 * p.X + 6 * p.Z),
		0.03 * math.sin(11 * p.Y)
	)
	local best, score = 1, -math.huge
	for i, axis in axes do
		local d = p:Dot(axis)
		if d > score then
			best, score = i, d
		end
	end
	return best
end

local function fragment(source, faces, inside)
	local mesh = assert(AssetService:CreateEditableMesh())
	local innerUV = mesh:AddUV(inside)
	local wallUV = { innerUV, innerUV, innerUV }
	local ids, edges = {}, {}
	local function vertex(id)
		local v = ids[id]
		if not v then
			local p = source:GetPosition(id)
			v = { outer = mesh:AddVertex(p), inner = mesh:AddVertex(p * 0.924), p = p }
			ids[id] = v
		end
		return v
	end
	local function edge(a, b)
		-- Deux sommets de couture UV peuvent occuper la même position.
		local opposite = edges[b.p]
		if opposite and opposite[a.p] then
			opposite[a.p] = nil
		else
			edges[a.p] = edges[a.p] or {}
			edges[a.p][b.p] = { a, b }
		end
	end
	local function lining(a, b, c)
		local face = mesh:AddTriangle(a, b, c)
		mesh:SetFaceUVs(face, wallUV)
	end
	local normals, uvs = {}, {}
	for _, face in faces do
		local verts = source:GetFaceVertices(face)
		local a, b, c = vertex(verts[1]), vertex(verts[2]), vertex(verts[3])
		local surface = mesh:AddTriangle(a.outer, b.outer, c.outer)
		local ns, ts = source:GetFaceNormals(face), source:GetFaceUVs(face)
		for j = 1, 3 do
			local n, t = ns[j], ts[j]
			normals[n] = normals[n] or mesh:AddNormal(source:GetNormal(n))
			uvs[t] = uvs[t] or mesh:AddUV(source:GetUV(t))
			ns[j], ts[j] = normals[n], uvs[t]
		end
		mesh:SetFaceNormals(surface, ns)
		mesh:SetFaceUVs(surface, ts)
		lining(c.inner, b.inner, a.inner)
		edge(a, b)
		edge(b, c)
		edge(c, a)
	end
	for _, row in edges do
		for _, pair in row do
			local a, b = pair[1], pair[2]
			lining(b.outer, a.outer, a.inner)
			lining(b.outer, a.inner, b.inner)
		end
	end
	local pivot = mesh:GetCenter()
	local center = pivot / source:GetSize()
	for _, v in mesh:GetVertices() do
		mesh:SetPosition(v, mesh:GetPosition(v) - pivot)
	end
	local size = mesh:GetSize() / source:GetSize()
	local status, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
	mesh:Destroy()
	assert(status == Enum.CreateContentResult.Success, tostring(status))
	local part = AssetService:CreateMeshPartAsync(content)
	part.Name = "Shell"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Color = Color3.new(1, 1, 1)
	return { part = part, center = center, size = size }
end

local function prepare(id, source, pixels)
	local center, bounds = source:GetCenter(), source:GetSize()
	local groups = {}
	for i in axes do
		groups[i] = {}
	end
	for _, face in source:GetFaces() do
		local v = source:GetFaceVertices(face)
		local p = (source:GetPosition(v[1]) + source:GetPosition(v[2]) + source:GetPosition(v[3])) / 3
		table.insert(groups[region((p - center) / bounds)], face)
	end
	local index, maxValue = 0, -math.huge
	for i = 0, buffer.len(pixels) - 4, 4 do
		local r, g, b = buffer.readu8(pixels, i), buffer.readu8(pixels, i + 1), buffer.readu8(pixels, i + 2)
		local value = -math.abs(r - 172) - math.abs(g - 145) - math.abs(b - 182)
		if value > maxValue then
			index, maxValue = i / 4, value
		end
	end
	local inside = Vector2.new(index % 192 + 0.5, math.floor(index / 192) + 0.5) / 192
	local pieces = {}
	for i, faces in groups do
		pieces[i] = fragment(source, faces, inside)
	end
	shells[id] = pieces
end

function EggShell.prepare(id, source, pixels)
	task.defer(function()
		local ok, reason = pcall(prepare, id, source, pixels)
		source:Destroy()
		if not ok then
			warn("Coque indisponible", id, reason)
		end
	end)
end

function EggShell.bind(view, tint)
	local egg = view:FindFirstChild("Companion", true)
	if not egg then
		return nil
	end
	local model = egg.Parent
	local parts = shells[model:GetAttribute("EggId")]
	if not parts then
		return nil
	end
	local groups = {}
	for i, template in parts do
		local part = template.part:Clone()
		part.TextureContent = egg.TextureContent
		part.Size = egg.Size * template.size
		part.CFrame = egg.CFrame * CFrame.new(egg.Size * template.center)
		part.Parent = view.EggWorld
		groups[i] = { part = part, base = part.CFrame, details = {} }
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= egg and part.Transparency < 1 then
			local p = egg.CFrame:PointToObjectSpace(part.Position) / egg.Size
			if part.Name == "Petal" or part.Name == "Pollen" then
				p = Vector3.new(0, -0.14, 0.5)
			end
			local group = groups[region(p)]
			group.details[part] = group.base:ToObjectSpace(part.CFrame)
		end
	end
	egg.Transparency = 1
	local core = Instance.new("Part")
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	core.Color = tint:Lerp(Color3.new(1, 1, 1), 0.48)
	core.Anchored = true
	core.CFrame = egg.CFrame * CFrame.new(0, -0.085 * egg.Size.Y, 0)
	core.Parent = view.EggWorld
	return function(crack, burst)
		core.Size = Vector3.one * egg.Size.X * (0.50 + burst * 0.44)
		for i, group in groups do
			local axis = axes[i]
			local gap = crack * (if i == 3 or i == 4 then 0.028 else 0.014)
			local travel = axis * (gap + burst * (0.62 + 0.1 * math.sin(5 * i)))
				+ Vector3.yAxis * (0.15 * burst - 0.42 * burst ^ 2)
			local angle = gap * 1.6 + burst * 1.9
			local spin = CFrame.Angles(angle * axis.Z, angle * math.sin(i), -angle * axis.X)
			local cf = group.base * CFrame.new(egg.Size.Y * travel) * spin
			group.part.CFrame = cf
			for part, relative in group.details do
				part.CFrame = cf * relative
			end
		end
	end
end

return EggShell
