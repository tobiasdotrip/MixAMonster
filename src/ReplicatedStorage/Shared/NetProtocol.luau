--!strict
-- NetProtocol.luau
-- Contrat reseau Client <-> Serveur (RemoteFunctions et RemoteEvents).
-- Conforme a docs/CONTRACTS.md §5 et §7.2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetProtocol = {}

NetProtocol.FOLDER_NAME = "Remotes"

NetProtocol.RF = table.freeze({
	GetState = "RF_GetState",
	HatchEgg = "RF_HatchEgg",
	BuyEgg = "RF_BuyEgg",
	PlaceEgg = "RF_PlaceEgg",
	LevelUp = "RF_LevelUp",
	PlaceCreature = "RF_PlaceCreature",
	MoveCreatureSlot = "RF_MoveCreatureSlot",
	ToggleLock = "RF_ToggleLock",
	PreviewFusion = "RF_PreviewFusion",
	FuseCreatures = "RF_FuseCreatures",
	BuyUpgrade = "RF_BuyUpgrade",
	ActivateWeatherBeacon = "RF_ActivateWeatherBeacon",
	InspectNeighborPlot = "RF_InspectNeighborPlot",
	UpdateSettings = "RF_UpdateSettings",
})

NetProtocol.RE = table.freeze({
	StateDelta = "RE_StateDelta",
	Announcement = "RE_Announcement",
	OfflineReward = "RE_OfflineReward",
	ArcState = "RE_ArcState",
})

-- Serveur : cree ou recupere idempotemment le dossier Remotes et tous les objets reseau.
function NetProtocol.ensureRemotes(): Folder
	local existing = ReplicatedStorage:FindFirstChild(NetProtocol.FOLDER_NAME)
	local folder: Folder
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = NetProtocol.FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end

	for _, rfName in pairs(NetProtocol.RF) do
		local rf = folder:FindFirstChild(rfName)
		if not rf or not rf:IsA("RemoteFunction") then
			if rf then
				rf:Destroy()
			end
			local newRf = Instance.new("RemoteFunction")
			newRf.Name = rfName
			newRf.Parent = folder
		end
	end

	for _, reName in pairs(NetProtocol.RE) do
		local re = folder:FindFirstChild(reName)
		if not re or not re:IsA("RemoteEvent") then
			if re then
				re:Destroy()
			end
			local newRe = Instance.new("RemoteEvent")
			newRe.Name = reName
			newRe.Parent = folder
		end
	end

	return folder
end

-- Client : attend le dossier Remotes et l'ensemble des RemoteFunctions / RemoteEvents.
function NetProtocol.waitForRemotes(timeoutSeconds: number?): Folder
	local timeout = timeoutSeconds or 30
	local folder = ReplicatedStorage:WaitForChild(NetProtocol.FOLDER_NAME, timeout)
	if not folder or not folder:IsA("Folder") then
		error("NetProtocol.waitForRemotes: dossier ReplicatedStorage/" .. NetProtocol.FOLDER_NAME .. " introuvable")
	end

	for _, rfName in pairs(NetProtocol.RF) do
		local rf = folder:WaitForChild(rfName, timeout)
		if not rf or not rf:IsA("RemoteFunction") then
			error("NetProtocol.waitForRemotes: RemoteFunction introuvable: " .. rfName)
		end
	end

	for _, reName in pairs(NetProtocol.RE) do
		local re = folder:WaitForChild(reName, timeout)
		if not re or not re:IsA("RemoteEvent") then
			error("NetProtocol.waitForRemotes: RemoteEvent introuvable: " .. reName)
		end
	end

	return folder
end

function NetProtocol.getRF(folder: Folder, rfName: string): RemoteFunction
	local inst = folder:FindFirstChild(rfName)
	if not inst or not inst:IsA("RemoteFunction") then
		error("NetProtocol.getRF: RemoteFunction manquante: " .. rfName)
	end
	return inst
end

function NetProtocol.getRE(folder: Folder, reName: string): RemoteEvent
	local inst = folder:FindFirstChild(reName)
	if not inst or not inst:IsA("RemoteEvent") then
		error("NetProtocol.getRE: RemoteEvent manquante: " .. reName)
	end
	return inst
end

return table.freeze(NetProtocol)
