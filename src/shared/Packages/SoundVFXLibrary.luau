--!strict
-- SoundVFXLibrary.luau
-- Catálogo de efeitos sonoros verificados no Roblox + gerador de partículas (Burst/Aura) e ondas de choque (Shockwave).

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

export type SoundKey =
	"Click"
	| "Hover"
	| "Pop"
	| "Coin"
	| "Success"
	| "LevelUp"
	| "Error"
	| "Explosion"
	| "Whoosh"
	| "MagicChime"

export type BurstPreset = "Sparks" | "Confetti" | "Magic" | "Dust"

local SOUNDS: { [SoundKey]: string } = {
	Click = "rbxassetid://6895079853",
	Hover = "rbxassetid://6895079775",
	Pop = "rbxassetid://9119713951",
	Coin = "rbxassetid://131323304",
	Success = "rbxassetid://4590657391",
	LevelUp = "rbxassetid://4590662766",
	Error = "rbxassetid://4590661086",
	Explosion = "rbxassetid://138186576",
	Whoosh = "rbxassetid://12222200",
	MagicChime = "rbxassetid://9113880169",
}

local SoundVFXLibrary = {
	Sounds = SOUNDS,
}

local function resolveSoundId(keyOrId: string): string
	local mapped = (SOUNDS :: any)[keyOrId]
	if mapped then
		return mapped
	end
	if string.find(keyOrId, "rbxassetid://", 1, true) then
		return keyOrId
	end
	return "rbxassetid://" .. keyOrId
end

-- Toca um som 2D (UI / Feedback local ou global) com variação opcional de pitch
function SoundVFXLibrary.play2D(keyOrId: SoundKey | string, volume: number?, pitch: number?, pitchJitter: number?)
	local sfx = Instance.new("Sound")
	sfx.SoundId = resolveSoundId(keyOrId)
	sfx.Volume = volume or 0.5
	local basePitch = pitch or 1.0
	local jitter = if pitchJitter then (math.random() * 2 - 1) * pitchJitter else 0
	sfx.PlaybackSpeed = math.clamp(basePitch + jitter, 0.3, 3.0)
	sfx.Parent = SoundService
	sfx:Play()
	Debris:AddItem(sfx, 4)
end

-- Toca um som 3D posicional no mundo
function SoundVFXLibrary.play3D(
	keyOrId: SoundKey | string,
	position: Vector3,
	volume: number?,
	pitch: number?,
	maxDistance: number?
)
	local host = Instance.new("Part")
	host.Name = "SFXHost3D"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Transparency = 1
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Position = position
	host.Parent = workspace

	local sfx = Instance.new("Sound")
	sfx.SoundId = resolveSoundId(keyOrId)
	sfx.Volume = volume or 0.65
	sfx.PlaybackSpeed = pitch or (0.95 + math.random() * 0.1)
	sfx.RollOffMaxDistance = maxDistance or 90
	sfx.RollOffMinDistance = 8
	sfx.Parent = host
	sfx:Play()

	Debris:AddItem(host, 4)
end

-- Emite uma explosão instantânea de partículas em uma posição do mundo
function SoundVFXLibrary.emitBurst(
	position: Vector3,
	color: Color3?,
	count: number?,
	preset: BurstPreset?
)
	local pColor = color or Color3.fromRGB(255, 215, 50)
	local emitCount = count or 22
	local mode = preset or "Sparks"

	local host = Instance.new("Part")
	host.Name = "VFXBurstHost"
	host.Size = Vector3.new(0.2, 0.2, 0.2)
	host.Transparency = 1
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Position = position
	host.Parent = workspace

	local att = Instance.new("Attachment")
	att.Parent = host

	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 4.5

	if mode == "Confetti" then
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 75, 75)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 215, 45)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(45, 220, 115)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 155, 255)),
		})
		pe.LightEmission = 0.35
		pe.Lifetime = NumberRange.new(0.9, 1.5)
		pe.Speed = NumberRange.new(16, 30)
		pe.Acceleration = Vector3.new(0, -32, 0)
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-240, 240)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.8, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
	elseif mode == "Dust" then
		pe.Color = ColorSequence.new(color or Color3.fromRGB(220, 220, 220))
		pe.LightEmission = 0.05
		pe.Lifetime = NumberRange.new(0.4, 0.75)
		pe.Speed = NumberRange.new(8, 16)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(0.6, 1.5),
			NumberSequenceKeypoint.new(1, 0),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
	else
		-- Sparks / Magic
		pe.Color = ColorSequence.new(pColor, Color3.new(1, 1, 1))
		pe.LightEmission = 0.9
		pe.Lifetime = NumberRange.new(0.35, 0.75)
		pe.Speed = NumberRange.new(14, 28)
		pe.Acceleration = Vector3.new(0, -18, 0)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.65),
			NumberSequenceKeypoint.new(0.5, 0.4),
			NumberSequenceKeypoint.new(1, 0),
		})
	end

	pe.Parent = att
	pe:Emit(emitCount)
	Debris:AddItem(host, 2.2)
end

-- Cria um anel expansivo de onda de choque (Shockwave) no chão ou ponto de impacto
function SoundVFXLibrary.spawnShockwaveRing(
	position: Vector3,
	maxRadius: number?,
	color: Color3?,
	duration: number?
)
	local targetDiameter = (maxRadius or 12) * 2
	local dur = duration or 0.45
	local ringColor = color or Color3.fromRGB(255, 210, 50)

	local ring = Instance.new("Part")
	ring.Name = "ShockwaveRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = ringColor
	ring.Transparency = 0.15
	ring.Size = Vector3.new(0.35, 1.5, 1.5)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace

	local tween = TweenService:Create(
		ring,
		TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.15, targetDiameter, targetDiameter),
			Transparency = 1,
		}
	)
	tween:Play()
	Debris:AddItem(ring, dur + 0.1)
end

return SoundVFXLibrary
