--!strict
local V = Vector3.new
local at = CFrame.new
local turn = CFrame.Angles
local palettes = {
	{"#209872", "#6CCA55", "#B6E65B", "#FF846B"},
	{"#177C85", "#32B89F", "#74E2B1", "#FFE268"},
	{"#C44E45", "#FF8541", "#FFD053", "#CA3256"},
	{"#8854A5", "#DF80C1", "#FFB2CB", "#9351DF"},
}

local function buildGarden(parent: Folder, ground: BasePart, index: number, butterflies, streams, trees)
	local origin = ground.CFrame * at(0, ground.Size.Y/2, 0)
	local rng = Random.new(712 + index)
	local colors = palettes[index]
	local folder = Instance.new("Folder")
	folder.Name = "Garden_" .. index
	local oval = Instance.new("Part")
	oval.Material = Enum.Material.SmoothPlastic
	local sphere = Instance.new("SpecialMesh")
	sphere.MeshType = Enum.MeshType.Sphere
	sphere.Parent = oval
	local function part(name: string, cf: CFrame, size: Vector3, color: string, block: boolean?): Part
		local p = if block then Instance.new("Part") else oval:Clone()
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Material = Enum.Material.SmoothPlastic
		p.Size = size
		p.CFrame = origin * cf
		p.Color = Color3.fromHex(color)
		p.CastShadow = size.Y >= 1.2
		p.Parent = folder
		return p
	end

	local function tree(x: number, y: number, z: number, s: number)
		local base = at(x,y,z) * turn(0,rng:NextNumber(-0.45,0.45),0)
		local parts = {}
		local function limb(name, dx, dy, dz, w, h, d, color, tilt)
			table.insert(parts, part(name, base * at(dx*s,dy*s,dz*s) * turn(0,0,tilt or 0), V(w,h,d)*s, color))
		end
		limb("Roots",0,0,0, 7,1,6,"#468957")
		limb("Trunk",0,3.8,0, 2.45,10,2.4,"#9D593C",-0.1)
		limb("Fork",-1.1,5,0, 1.3,6,1.4,"#A65635",0.76)
		limb("Canopy",0,8,0, 11,7,9,colors[1])
		limb("Canopy",-3.3,9,0, 8,6.6,7,colors[2],0.3)
		limb("Canopy",3.3,9.4,0.4, 7.6,7.3,7,colors[2],-0.4)
		limb("Canopy",0,12,0, 9.5,8,8.5,colors[3],0.24)
		limb("Canopy",-0.8,9.3,2.7, 7,5.5,5,colors[2])
		if math.abs(x)>39 then return end
		table.insert(trees,{center=(origin*base*at(0,9*s,0)).Position, radius=8.5*s, parts=parts, hidden=false})
		for j = 1, 5 do
			local a = j * 1.25
			limb("Fruit",4.65*math.cos(a),7.3+math.sin(j*3.4),4.4*math.sin(a),1.25,1.45,1.25,colors[4])
		end
	end

	local function flower(x: number, y: number, z: number, s: number, color: string)
		local base = at(x,y,z) * turn(-0.75,rng:NextNumber(-0.8,0.8),0)
		for j = 1, 5 do
			part("Petal",base * turn(0,0,j*math.pi*0.4) * at(0,0.34*s,0),V(0.52,0.68,0.28)*s,color)
		end
		part("Pollen",base * at(0,0,0.13*s),V(0.58,0.58,0.38)*s,"#FFBC29")
	end

	local function bed(x: number, z: number, s: number)
		part("Moss",at(x,0,z),V(6,0.62,3.6)*s,"#52AB59")
		for i = -2, 2 do
			local h = rng:NextNumber(1.2,2.2)
			part("Leaf",at(x+i*s*0.7,h*s*0.43,z) * turn(0,0,-i*0.46),V(1.12,h,1.5)*s,if i%2 == 0 then "#8FD944" else "#32AC69")
		end
		flower(x-0.68*s,1.4*s,z+0.58*s,s,colors[4])
		flower(x+0.65*s,s,z+0.81*s,0.8*s,"#FFF9D8")
	end

	for i = -5, 5 do
		local h = rng:NextNumber(14,32)
		local z = rng:NextNumber(-114,-102)
		part("Highlands",at(i*34,h*0.18,z),V(61,h*1.65,53),if i%2==0 then "#639DA5" else "#80B6B6")
		part("Highlands",at(i*31,0,z+24),V(58,h*1.12,53),"#56B397")
	end

	for _, side in {-1,1} do
		for i = 1, 6 do
			local x = side*rng:NextNumber(51,67)
			local z = i*17-65
			part("Knoll",at(x,-2,z),V(36,20,34),"#64BE68")
			tree(x,6,z,rng:NextNumber(0.95,1.7))
		end
		for i = 2, 4 do
			tree(side*(9*i+1),-1.6,-40-rng:NextNumber(0,9),rng:NextNumber(0.78,1.36))
		end
		tree(side*25,-0.6,-18,0.93)
		tree(side*27,-0.6,7,0.88)
		tree(side*23,-0.6,25,1.15)
		tree(side*12,-1.7,43,0.83)
		tree(side*24,-1.7,58,1.12)

		for i = 1, 10 do
			local x, z = side*rng:NextNumber(29.5,33), i*6-34
			part("Hedge",at(x,0,z),V(6,rng:NextNumber(2.4,5.8),8),if i%2==0 then "#33A571" else "#76C74D")
		end
		for _, pos in {{22,-23,1.55},{15,-15,1.22},{24,-4,1.45},{22,18,1.6},{8,24,1.22},{11,10,0.83},{9,-11,0.86},{5,-4,0.65},{5,4,0.65},{6,17,0.82}} do
			bed(side*pos[1],pos[2],pos[3])
		end
		for i = 1, 6 do
			local x = side*(4.8+i*0.46)
			part("Pebble",at(x,0.03,13+i*2.85) * turn(0,i,0),V(1.7,0.57,1.15),"#F2C989")
		end
		for i = 1, 3 do
			local base = at(side*(16+i*1.2),0,-7+0.6*i)
			local s = if i==2 then 1.15 else 0.67
			part("Stem",base * at(0,s*0.75,0),V(0.85,1.9,0.85)*s,"#FFE6BC")
			part("Cap",base * at(0,1.6*s,0),V(2.4,1.45,2.4)*s,colors[4])
			part("Spot",base * at(0.35*s,2.1*s,0.58*s),V(0.54,0.36,0.48)*s,"#FFFADE")
		end
	end
	for i = -6, 6 do
		part("Hedge",at(i*4.65,0,-30.7),V(6,rng:NextNumber(3,5),5),if i%2==0 then "#3DA56F" else "#6DC745")
	end

	local falls = at(-7,-1.25,-55)
	for i = -2, 2 do
		local h = if i == 0 then 13 else 17-math.abs(i)*3
		local base = falls * at(i*6,0,-math.abs(i)*1.6)
		part("Cliff",base * at(0,h/2,0),V(8,h,10),"#708D92",true)
		part("Ledge",base * at(0,h,0),V(11,3,12),"#7ED05C")
	end
	for i = -2, 2 do
		local cf = falls * at(i*1.48,7.2,5.7)
		part("Cascade",cf,V(1.5,14.4,1.8),if i%2 == 0 then "#6AE6EA" else "#45C9E6",true)
		part("Crest",cf * at(0,7,-0.6),V(2.4,1.6,3),"#B9FCFF")
		part("Foam",cf * at(0,-5,1.7),V(4,4,4),"#E3FFFF")
		local streak = part("Stream",cf * at(0.32,0,0.93),V(0.22,3,0.1),"#CCFFFF")
		table.insert(streams,{part=streak, base=streak.CFrame})
	end
	part("Basin",falls * at(0,0.25,11),V(25,1.2,16),"#48D2E4")
	for _, side in {-1,1} do
		for j = -4,4 do
			local vine = at(side*29.2,9.5-math.max(0,math.abs(j)-1)*0.84,-6+j*1.6)
			part("Vine",vine,V(2.2,1.8,2.7),if j%2==0 then colors[2] else colors[1])
			if j%2==0 then
				part("Blossom",vine * at(-side*0.52,-0.75,0),V(1.05,1.22,1.1),colors[4])
			end
		end
		for i = -5,5 do
			local cf = at(side*14.5+i*1.25,9.3-math.max(0,math.abs(i)-1.4)*0.74,-29.2)
			part("Vine",cf,V(2.4,1.6,2.1),if i%2==0 then colors[2] else colors[1])
			if i%2 == 0 then
				local cord = 1.5+0.22*math.abs(i)
				part("Cord",cf * at(0,-cord/2,0),V(0.09,cord,0.09),"#9C5D39",true)
				part("Lantern",cf * at(0,-cord,0),V(0.63,0.85,0.63),"#FFE383").Material = Enum.Material.Neon
				part("Brass",cf * at(0,-cord+0.4,0),V(0.6,0.24,0.6),"#CA7942")
			end
		end
		bed(side*12,60,1.6)
	end
	for i = 0, 13 do
		local cf = turn(0,i*math.pi/7,0) * at(0,0.35,3.54)
		part("NestLeaf",cf * turn(-0.45,0,0),V(1.3,0.52,1.77),if i%2==0 then colors[2] else colors[1])
		if i%2==0 then
			part("Seed",cf * at(0,0.34,0.36),V(0.33,0.37,0.33),"#FFB23D")
		end
	end
	for i = 0, 2 do
		local center = at(0,0,96) * turn(0,math.rad(15+i*30),0)
		part("SunRay",center * at(0,0.028,-12),V(1.9,0.085,5.3),"#FFF2BE")
		part("SunRay",center * at(0,0.028,-16),V(1.1,0.085,1.1),"#F89E40")
	end
	local crown = at(0,0,96) * turn(0,math.pi/4,0)
	for i = -1, 1 do
		local stem = crown * turn(0,0.43*i,0)
		part("Sepal",stem * at(0,2.4,-3.3) * turn(-0.58,0,0),V(2.9,5.6,1.3),colors[1])
		part("Bud",stem * at(0,3.65,-4.3),V(1,1,1),colors[3])
		part("Crown",stem * at(0,10.6,-2.3) * turn(-0.69,0,0),V(1.7,4.6,1.1),colors[2])
	end
	part("ArchBranch",crown * at(0,6.6,-3.25) * turn(-0.4,0,0),V(1.2,11,1.2),"#995A37")
	part("Bloom",crown * at(0,11,-5.7),V(1.6,1.6,1.6),colors[4])
	for i=1,5 do
		part("Bloom",crown * at(0,11,-5.7) * turn(0,0,i*1.2566) * at(0,1.35,0),V(1.82,2.35,1.25),colors[3])
	end
	local pool = at(27,-1.16,45)
	part("Pond",pool,V(31,0.5,22),"#41CEDE")
	for i = 1, 18 do
		local a = i*math.pi/9
		local rim = pool * at(math.sin(a)*15.2,0,math.cos(a)*10.7)
		part("Rock",rim,V(6,rng:NextNumber(1.5,4),5),if i%3==0 then "#7BC853" else "#ABADA1")
		if i%3 == 0 then
			part("Lily",pool * at(math.sin(a)*10,0.25,math.cos(a)*6),V(3,0.2,3),"#79D84E")
			flower(27+math.sin(a)*10,-0.5,45+math.cos(a)*6,1.2,"#FF93BF")
		end
	end

	for _, x in {-6,6,-18,18} do
		local base = at(x,if math.abs(x)>8 then 3 else 1.8,if math.abs(x)>8 then 13 else -4)
		local wings = {}
		for _, side in {-1,1} do
			local wing = part("Butterfly",base * at(side*0.23,0,0),V(0.5,0.12,0.72),if x>0 then "#FFBB25" else "#56E3FF")
			table.insert(wings,wing)
		end
		table.insert(butterflies,{base=origin * base, wings=wings})
	end
	oval:Destroy()
	folder.Parent = parent
end

return function(parent: Folder)
	local butterflies, streams, trees = {}, {}, {}
	task.spawn(function()
		local world = workspace:WaitForChild("MixAMonsterWorld")
		for index = 1, 4 do
			local plot = world:WaitForChild("Plot_" .. index)
			buildGarden(parent, plot:WaitForChild("PlotGround") :: BasePart, index, butterflies, streams, trees)
			task.wait()
		end
	end)
	local nextCheck = 0
	return function(t: number, camera: Vector3, reduced: boolean)
		if t >= nextCheck then
			nextCheck = t + 0.1
			for _, tree in trees do
				local hidden = (tree.center-camera).Magnitude < tree.radius
				if hidden ~= tree.hidden then
					tree.hidden = hidden
					for _, p in tree.parts do
						p.LocalTransparencyModifier = if hidden then 0.92 else 0
					end
				end
			end
		end
		if reduced then return end
		for i, streak in streams do
			if (streak.base.Position-camera).Magnitude < 112 then
				streak.part.CFrame = streak.base * at(0,5-(t*7+i*2.7)%9,0)
			end
		end
		for i, insect in butterflies do
			if (insect.base.Position - camera).Magnitude < 48 then
				local a = t*0.92+i*3.7
				local cf = insect.base * at(1.85*math.sin(a),0.42*math.cos(2.1*a),1.5*math.sin(a*1.9)) * turn(0,a,0)
				local flap = 0.47+math.sin(t*18+i)*0.78
				for j, wing in insect.wings do
					local side = if j == 1 then -1 else 1
					wing.CFrame = cf * turn(0,0,side*flap) * at(side*0.23,0,0)
				end
			end
		end
	end
end
