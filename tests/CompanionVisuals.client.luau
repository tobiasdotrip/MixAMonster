-- À exécuter sur le client en mode Play, hors de la place distribuée.
local shared = game.ReplicatedStorage.Shared
local config = require(shared.GameConfig)
local visuals = require(shared.CreatureVisuals)
local dress = require(game.Players.LocalPlayer.PlayerScripts.Client.Companions)

local motion = require(game.Players.LocalPlayer.PlayerScripts.Client.PetMotion)
local checked = 0
for _, species in config.SPECIES_ORDER do
	local seen = {}
	local function appearance(mutations)
		local model = visuals.createCreatureModel({
			speciesId = species,
			mutations = mutations,
			size = "Titanic",
			reducedMotion = true,
		})
		local mesh = assert(dress(model), "Maillage absent pour " .. species)
		assert(math.max(mesh.Size.X, mesh.Size.Z) <= 6.5, "Empreinte dépassée pour " .. species)
		assert(model.Hitbox.CanQuery and not mesh.CanQuery, "Sélection impossible pour " .. species)
		if #mutations == 0 then
			local center = mesh.CFrame
			local bones = motion.bind(mesh)
			local head = mesh:FindFirstChild("Gaze", true)
			local stance = mesh:FindFirstChild("Stance", true)
			local start = stance.TransformedWorldCFrame
			motion.pose(bones, species, 1.3, 0.2, mesh.Size.Y, 0.12, 0.25)
			assert(head.Transform ~= CFrame.identity, species .. " sans mouvement")
			assert(stance.TransformedWorldCFrame == start and mesh.CFrame == center, species .. " quitte son socle")
			motion.reset(bones)
			assert(head.Transform == CFrame.identity, species .. " conserve la pose en mouvement réduit")
		end
		local image = game:GetService("AssetService"):CreateEditableImageAsync(mesh.TextureContent)
		local pixels = buffer.tostring(image:ReadPixelsBuffer(Vector2.zero, image.Size))
		image:Destroy()
		model:Destroy()
		return pixels
	end

	seen[appearance({})] = "base"
	checked += 1
	for _, mutation in config.MUTATION_ORDER do
		local pixels = appearance({ mutation })
		assert(
			not seen[pixels],
			species .. " a une texture identique pour " .. mutation .. " et " .. tostring(seen[pixels])
		)
		seen[pixels] = mutation
		checked += 1
	end
	assert(seen[appearance(config.MUTATION_ORDER)] == "Void", "Priorité des mutations de " .. species)
	task.wait()
end
for _, id in config.EGG_ORDER do
	local model = visuals.createEggModel(id, true)
	local mesh = assert(dress(model), id)
	assert(mesh.TextureContent ~= Content.none and model.Hitbox.CanQuery and not mesh.CanQuery, id)
	assert(model:FindFirstChild("ArcChargedBadge", true), id .. " perd son indicateur de charge")
	model:Destroy()
end
-- Une éclosion doit séparer de vrais fragments texturés dans le ViewportFrame.
local player = game.Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Parent = player.PlayerGui
local reveal = require(player.PlayerScripts.Client.PortraitReveal).newRevealOverlay(gui, {})
for _, id in config.EGG_ORDER do
	reveal:showHatch({
		eggId = id,
		creature = { speciesId = config.EGGS[id].pool[1].speciesId, mutations = { "Galaxy" }, size = "Normal" },
	})
	local frames = {}
	for _, part in gui:GetDescendants() do
		if part:IsA("MeshPart") and part.Transparency == 0 and part.TextureContent ~= Content.none then
			frames[part] = part.CFrame
		end
	end
	task.wait(0.65)
	local moved = 0
	for part, start in frames do
		if part.Parent and (part.Position - start.Position).Magnitude > 0.005 then
			moved += 1
		end
	end
	reveal:close()
	assert(moved >= 2, id .. " ne se fracture pas en 3D")
	assert(not gui:FindFirstChildWhichIsA("ViewportFrame", true), id .. " conserve le portrait après fermeture")
end
gui:Destroy()
return checked
