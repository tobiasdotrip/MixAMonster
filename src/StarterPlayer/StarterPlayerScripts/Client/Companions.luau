--!strict
local addDetails = require(script.Parent:WaitForChild("ModelDetails"))
local EggShell = require(script.Parent:WaitForChild("EggShell"))
local PetMotion = require(script.Parent:WaitForChild("PetMotion"))
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GameConfig"))
type Template = { part: MeshPart, skins: { [string]: Content } }
local templates: { [string]: Template } = {}

local palettes: { [string]: { string } } = {
	Golden = { "0E081B", "482210", "C85D08", "F58907", "FFC519", "FFDF6A", "FFF19A", "FFFEF1" },
	Frozen = { "061430", "143B8C", "137DD6", "21AFED", "4DDCFF", "AAF3FF", "D6FAFF", "FFFFFF" },
	Electric = { "06091E", "0D1D59", "1041A6", "008BEE", "18EAFF", "FFAB00", "FFF024", "FFFEDE" },
	Galaxy = { "020113", "090628", "261567", "5327C9", "B531D4", "FF83BA", "56BEFF", "E6F9FF" },
	Void = { "030113", "16122E", "39256D", "42208F", "150B3C", "7634CD", "5CDDFB", "FFFFF5" },
}

local gradients: { [string]: buffer } = {}
for name, stops in palettes do
	local lut = buffer.create(256 * 4)
	for value = 0, 255 do
		local t = value / 255 * (#stops - 1)
		local i = math.min(math.floor(t) + 1, #stops - 1)
		local color = Color3.fromHex(stops[i]):Lerp(Color3.fromHex(stops[i + 1]), t - i + 1)
		buffer.writeu8(lut, value * 4, math.round(color.R * 255))
		buffer.writeu8(lut, value * 4 + 1, math.round(color.G * 255))
		buffer.writeu8(lut, value * 4 + 2, math.round(color.B * 255))
		buffer.writeu8(lut, value * 4 + 3, 255)
	end
	gradients[name] = lut
end

local clouds = buffer.create(192 * 192)
for i = 0, buffer.len(clouds) - 1 do
	local x, y = (i % 192) / 19, math.floor(i / 192) / 19
	local cloud = math.noise(x, y, 0.5) * 56 + math.noise(x * 3, y * 3, 0.1) * 21
	buffer.writei8(clouds, i, math.round(cloud))
end

local function texture(pixels: buffer): Content
	local image = assert(AssetService:CreateEditableImage({ Size = Vector2.new(192, 192) }))
	image:WritePixelsBuffer(Vector2.zero, image.Size, pixels)
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(image))
	image:Destroy()
	assert(result == Enum.CreateContentResult.Success, tostring(result))
	return content
end

local function skin(src: buffer, name: string): Content
	local lut = gradients[name]
	local out = buffer.create(buffer.len(src))
	for i = 0, buffer.len(src) - 4, 4 do
		local r, g, b = buffer.readu8(src, i), buffer.readu8(src, i + 1), buffer.readu8(src, i + 2)
		local tone = math.floor((r * 3 + g * 4 + b) / 8)
		if (name == "Galaxy" or name == "Void") and tone > 60 then
			if (i * 37 + tone * 13) % 107 == 0 then
				tone = 255
			elseif name == "Galaxy" then
				tone = math.clamp(tone + buffer.readi8(clouds, i / 4), 35, 255)
			end
		end
		buffer.writeu32(out, i, buffer.readu32(lut, tone * 4))
	end
	return texture(out)
end

local function decode(source: ModuleScript, id: string): Template
	local encoded = EncodingService:Base64Decode(buffer.fromstring(require(source)))
	local data = EncodingService:DecompressBuffer(encoded, Enum.CompressionAlgorithm.Zstd)
	local mesh = assert(AssetService:CreateEditableMesh())

	local cursor = 4
	local vertices, normals, uvs = {}, {}, {}
	for i = 1, buffer.readu16(data, 0) do
		vertices[i] = mesh:AddVertex(
			Vector3.new(
				buffer.readi16(data, cursor),
				buffer.readi16(data, cursor + 2),
				buffer.readi16(data, cursor + 4)
			) / 32767
		)
		normals[i] = mesh:AddNormal(
			Vector3.new(
				buffer.readi8(data, cursor + 6),
				buffer.readi8(data, cursor + 7),
				buffer.readi8(data, cursor + 8)
			).Unit
		)
		uvs[i] = mesh:AddUV(Vector2.new(buffer.readu16(data, cursor + 9), buffer.readu16(data, cursor + 11)) / 65535)
		cursor += 13
	end
	for _ = 1, buffer.readu16(data, 2) do
		local a, b, c =
			buffer.readu16(data, cursor) + 1, buffer.readu16(data, cursor + 2) + 1, buffer.readu16(data, cursor + 4) + 1
		local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[c])
		mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		mesh:SetFaceUVs(face, { uvs[a], uvs[b], uvs[c] })
		cursor += 6
	end
	if not GameConfig.EGGS[id] then
		PetMotion.skin(mesh, vertices, id)
	end
	local pixels = buffer.create(192 * 192 * 4)
	buffer.copy(pixels, 0, data, cursor)
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
	if GameConfig.EGGS[id] then
		EggShell.prepare(id, mesh, pixels)
	else
		mesh:Destroy()
	end
	assert(result == Enum.CreateContentResult.Success, tostring(result))
	local part = AssetService:CreateMeshPartAsync(content)
	part.TextureContent = texture(pixels)
	part.Name = "Companion"
	part.Color = Color3.new(1, 1, 1)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	local skins = {}
	if not GameConfig.EGGS[id] then
		for name in palettes do
			skins[name] = skin(pixels, name)
		end
	end
	return { part = part, skins = skins }
end

local function loadTemplate(id: string)
	local name = id:sub(1, 1):upper() .. id:sub(2) .. "Data"
	local ok, result = pcall(decode, script.Parent:WaitForChild(name) :: ModuleScript, id)
	if ok then
		templates[id] = result
	else
		warn("Modèle natif utilisé pour " .. id, result)
	end
end

for _, id in GameConfig.EGG_ORDER do
	loadTemplate(id)
end
for _, id in GameConfig.SPECIES_ORDER do
	loadTemplate(id)
end

local eggSizes = {
	egg_meadow = Vector3.new(2.58, 3.39, 2.31),
	egg_storm = Vector3.new(2.3, 3.36, 2.32),
	egg_abyss = Vector3.new(2.42, 3.36, 2.4),
}

local function dress(model: Model): MeshPart?
	local egg = model:GetAttribute("EggId")
	local species = tostring(egg or model:GetAttribute("SpeciesId"))
	local template = templates[species]
	local root = model.PrimaryPart
	if not template or not root then
		return nil
	end
	local bounds = if egg then eggSizes[egg] else model:GetAttribute("VisualSize") :: Vector3
	local h = bounds.Y
	local mesh = template.part:Clone()
	mesh.Size = bounds
	mesh.CFrame = root.CFrame * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, math.pi, 0)
	local function updateSurface()
		local mutation = model:GetAttribute("SurfaceMutation")
		mesh.TextureContent = template.skins[mutation] or template.part.TextureContent
		mesh.Material = if mutation == "Golden" then Enum.Material.Metal else template.part.Material
		mesh.Reflectance = if mutation == "Golden" then 0.12 else 0
	end
	updateSurface()
	local function hideFallback(p: Instance)
		if egg and p.Name:sub(1, 3) == "Arc" then
			return
		end
		if p:IsA("BasePart") and p.Name ~= "Hitbox" and not p:FindFirstAncestor("MutationVisuals") then
			p.LocalTransparencyModifier = 1
			p.Transparency = 1
			p.CastShadow = false
		end
	end
	for _, p in model:GetDescendants() do
		hideFallback(p)
	end
	mesh.Parent = model
	addDetails(model, species, root.CFrame, bounds)
	if species == "lumelle" or species == "pinflamme" then
		local details = {}
		for _, p in model:GetChildren() do
			if
				p:IsA("BasePart")
				and (p.Name == "Sprig" or p.Name == "Ember" or p.Name == "MoonPearl" or p.Name == "MoonGlint")
			then
				details[p] = p.Color
			end
		end
		local function refreshDetails()
			local mutation = model:GetAttribute("SurfaceMutation")
			local palette = palettes[mutation]
			for p, base in details do
				p.Color = if palette and p.Name ~= "MoonGlint"
					then Color3.fromHex(palette[if mutation == "Void" then 7 else 5])
					else base
				if species == "lumelle" then
					p.Transparency = if model:GetAttribute("HasGalaxy") then 1 else 0
				end
			end
		end
		refreshDetails()
		if model:IsDescendantOf(workspace) then
			model:GetAttributeChangedSignal("SurfaceMutation"):Connect(refreshDetails)
			if species == "lumelle" then
				model:GetAttributeChangedSignal("HasGalaxy"):Connect(refreshDetails)
			end
		end
	end
	if model:IsDescendantOf(workspace) then
		if egg then
			model.DescendantAdded:Connect(hideFallback)
			return mesh
		end
		local shadow = Instance.new("Part")
		shadow.Name = "ContactShadow"
		shadow.Size = Vector3.new(0.7 * h, 0.06, 0.65 * h)
		shadow.CFrame = root.CFrame * CFrame.new(0, 0.015, -0.07 * h)
		shadow.Material = Enum.Material.SmoothPlastic
		shadow.Color = Color3.fromRGB(73, 47, 51)
		shadow.Transparency = 0.72
		shadow.Anchored = true
		shadow.CanCollide = false
		shadow.CanQuery = false
		shadow.CanTouch = false
		shadow.CastShadow = false
		local oval = Instance.new("SpecialMesh")
		oval.MeshType = Enum.MeshType.Sphere
		oval.Parent = shadow
		shadow.Parent = model

		-- La réplication peut livrer le visage et les accessoires après la racine.
		model.DescendantAdded:Connect(hideFallback)
		model:GetAttributeChangedSignal("SurfaceMutation"):Connect(updateSurface)
	end
	return mesh
end

return dress
