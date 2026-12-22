--!strict
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

-- Effets du Creator Store, Roblox et ProSoundEffects.
local clips: { [string]: number } = {
	crack = 9113959343,
	whoosh = 15674975792,
	shimmer = 9126073001,
	magic = 9116395089,
	gold = 9113849492,
	frost = 9125610574,
	zap = 9114277757,
	reverse = 9119707271,
	echo = 9120984892,
	throb = 9114288578,
	boom = 9126009582,
	deep = 9125484367,
}
local sources: { [string]: Sound } = {}
local preload = {}
for key, id in clips do
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = "rbxassetid://" .. id
	sources[key] = sound
	table.insert(preload, sound)
end
task.defer(function()
	pcall(function()
		ContentProvider:PreloadAsync(preload)
	end)
end)

return function(theme: string, fusion: boolean, hit: number, short: boolean)
	local mix = Instance.new("SoundGroup")
	mix.Name = "RevealAudio"
	mix.Parent = SoundService
	local function cue(at: number, clip: string, gain: number, speed: number, offset: number?)
		task.delay(math.max(0, at), function()
			if not mix.Parent then
				return
			end
			local sound = sources[clip]:Clone()
			sound.Volume = gain
			sound.PlaybackSpeed = speed
			sound.SoundGroup = mix
			sound.Parent = mix
			sound.TimePosition = offset or 0
			sound:Play()
		end)
	end

	if not short then
		if fusion then
			cue(0, "whoosh", 0.24, 1.35)
			cue(hit * 0.32, "whoosh", 0.23, 1.72)
		else
			cue(hit * 0.18, "crack", 0.44, 1.34, 0.16)
			if hit > 1 then
				cue(hit * 0.48, "crack", 0.38, 1.04, 0.16)
			end
		end
		if theme == "Void" then
			cue(0, "throb", 0.15, 0.74)
			cue(hit - 1.42, "reverse", 0.52, 0.91)
			-- Le silence commence avant l'impact, même si le chargement a pris du retard.
			task.delay(hit - 0.21, function()
				if mix.Parent then
					mix:ClearAllChildren()
				end
			end)
		elseif hit > 0.8 then
			cue(hit - 0.76, "reverse", 0.26, 1.36)
		end
	end
	if theme == "Void" then
		cue(hit, "deep", 0.32, 0.85)
		cue(hit, "boom", 0.54, 1.05)
		cue(hit + 0.14, "magic", 0.86, 0.62)
		cue(hit + 0.38, "shimmer", 0.48, 1.19, 0.09)
	elseif theme == "Galaxy" then
		cue(hit, "echo", 0.83, 0.88, 0.17)
		cue(hit, "magic", 0.88, 0.92)
		cue(hit + 0.22, "shimmer", 0.46, 1.5, 0.08)
	elseif theme == "Electric" then
		cue(hit, "zap", 0.58, 1.13)
		cue(hit + 0.14, "zap", 0.4, 1.62)
		cue(hit + 0.16, "shimmer", 0.38, 1.34, 0.08)
	elseif theme == "Frozen" then
		cue(hit, "frost", 0.22, 1.23, 0.49)
		cue(hit + 0.09, "magic", 0.78, 1.48)
	elseif theme == "Golden" then
		cue(hit, "gold", 0.85, 1.18, 0.1)
		for i = 0, 2 do
			cue(hit + i * 0.095, "shimmer", 0.47, 2 ^ (i / 3), 0.1)
		end
	else
		cue(hit, if fusion then "magic" else "shimmer", 0.56, if fusion then 1.24 else 1.08, 0.08)
	end
	if hit > 1.3 and theme ~= "Void" then
		cue(hit, "boom", 0.33, 1.36)
	end
	return mix
end
