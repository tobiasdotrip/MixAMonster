--!strict
local PetMotion = {}

-- Positions relatives à la hauteur du GLB. Les sommets des pieds restent liés à Stance.
local function joints(h: number, x: number): { { any } }
	return {
		{ "Stance", 0, Vector3.zero },
		{ "Chest", 1, Vector3.new(0, -0.26 * h, 0) },
		{ "Gaze", 2, Vector3.new(0, -0.04 * h, 0) },
		{ "LeftTip", 3, Vector3.new(-0.2 * x, 0.25 * h, 0) },
		{ "RightTip", 3, Vector3.new(0.2 * x, 0.25 * h, 0) },
		{ "Tail", 2, Vector3.new(0, -0.23 * h, 0) },
		{ "LeftWing", 2, Vector3.new(-0.12 * x, -0.08 * h, 0) },
		{ "RightWing", 2, Vector3.new(0.12 * x, -0.08 * h, 0) },
	}
end

local function smooth(v: number): number
	local t = math.clamp(v, 0, 1)
	return t * t * (3 - 2 * t)
end

function PetMotion.skin(mesh: EditableMesh, vertices: { number }, species: string)
	local ids = {}
	local bounds = mesh:GetSize()
	for i, j in joints(bounds.Y, bounds.X) do
		ids[i] = mesh:AddBone({ Name = j[1], ParentId = ids[j[2]], CFrame = CFrame.new(j[3]), Virtual = false })
	end
	local winged = species == "lumelle" or species == "pyrotonnerre" or species == "vapeurix"
	local tailed = species == "pinflamme" or species == "braison" or species == "brindille" or species == "vapeurix"
	for _, v in vertices do
		local p = mesh:GetPosition(v)
		local y = p.Y / bounds.Y + 0.5
		local torso = smooth((y - 0.09) / 0.22)
		local head = smooth((y - 0.39) / 0.16)
		local tip = smooth((y - 0.76) / 0.18)
		local extremity = if p.X < 0 then 4 else 5
		local influence = tip
		if winged and y < 0.7 then
			local back = if species == "lumelle" then smooth((0.045 - p.Z) / 0.10) else 1
			influence = smooth((math.abs(p.X) / bounds.X - 0.15) / 0.21) * back * smooth((0.65 - y) / 0.18)
			extremity += 3
		elseif tailed and y < 0.54 then
			influence = smooth((-p.Z / bounds.Z - 0.11) / 0.18) * smooth((0.52 - y) / 0.16)
			extremity = 6
		end
		influence *= smooth((y - 0.09) / 0.09)
		local mid = torso * (1 - influence)
		mesh:SetVertexBones(v, { ids[1], ids[2], ids[3], ids[extremity] })
		mesh:SetVertexBoneWeights(v, { (1 - torso) * (1 - influence), mid * (1 - head), mid * head, influence })
	end
end

function PetMotion.bind(part: MeshPart)
	local bones: { Bone } = {}
	local rig = joints(part.Size.Y, part.Size.X)
	for i, j in rig do
		local parent = bones[j[2]]
		local bone = Instance.new("Bone")
		bone.Name = j[1]
		bone.Position = j[3] - (if parent then rig[j[2]][3] else Vector3.zero)
		bone.Parent = parent or part
		bones[i] = bone
	end
	return bones
end

function PetMotion.reset(bones: { Bone })
	for _, bone in bones do
		bone.Transform = CFrame.identity
	end
end

function PetMotion.pose(
	bones: { Bone },
	id: string,
	time: number,
	phase: number,
	height: number,
	gaze: number,
	react: number
)
	local stone = id == "ferroc" or id == "foudroche"
	local speed = if stone then 0.72 elseif id == "voltine" then 1.24 else 1
	local t = time * (speed + 0.05 * math.sin(phase)) + phase
	local breath = math.sin(2.42 * t)
	local look = math.sin(0.88 * t) * smooth((math.sin(t * 0.68) + 0.4) / 1.2)
	local twitch = math.max(0, math.cos(t * 1.6)) ^ 10 * math.sin(t * 15)
	local pitch = 0.029 * breath + 0.09 * look + 0.11 * react
	local sway = if stone then 0.028 else 0.075
	bones[2].Transform = CFrame.new(0, height * (0.012 * breath + 0.045 * react), 0)
		* CFrame.Angles(pitch * 0.38, 0, sway * 0.35 * math.sin(1.54 * t))
	bones[3].Transform = CFrame.Angles(pitch, gaze * 0.8 + 0.23 * look, sway * math.sin(t + 0.2) + react * 0.09)
	bones[4].Transform = CFrame.Angles(0.1 * twitch, 0, 0.19 * twitch - 0.13 * react)
	bones[5].Transform = CFrame.Angles(0, 0, -0.13 * twitch + 0.13 * react)
	bones[6].Transform = CFrame.Angles(0.055 * math.cos(3 * t), 0.38 * math.sin(t * 2.7) + react * 0.14, 0)
	local flap = if id == "lumelle" then 0.42 * math.sin(7.6 * t) else 0.18 * math.sin(4.1 * t)
	bones[7].Transform = CFrame.Angles(0, -flap, -0.1 * breath - 0.22 * react)
	bones[8].Transform = CFrame.Angles(0, flap, 0.1 * breath + 0.22 * react)
end

return PetMotion
