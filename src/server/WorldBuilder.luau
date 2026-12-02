--!strict
-- WorldBuilder.luau
-- Idempotent Studio Edit & Server startup builder for Workspace.Facility:
-- Hub, 6 Bases (18 Blender Capsules each), 5 themed Sectors (Blender VaultDoors & Security Props),
-- TeleportPads, and AtmospherePresets lighting.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local AtmospherePresets = require(Packages:WaitForChild("AtmospherePresets"))
local WorldBuilderKit = require(Packages:WaitForChild("WorldBuilderKit"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local SectorsConfig = require(ConfigFolder:WaitForChild("SectorsConfig"))

local HYDRATE_TAG = "BlenderHydratable"

local HUB_RADIUS = 48.0
local BASE_FRONT_RADIUS = 48.0
local SECTOR_FRONT_RADIUS = 48.0
local SECTOR_LENGTH = 130.0
local BASE_LENGTH = 67.5

-- Angles measured clockwise from -Z (North = 0 deg)
local BASE_ANGLES_DEG: { number } = { 252.0, 223.2, 194.4, 165.6, 136.8, 108.0 }

type SectorTheme = {
	AngleDeg: number,
	FloorColor: Color3,
	WallColor: Color3,
	AccentColor: Color3,
	StripeColor: Color3,
	PadColor: Color3,
	HasCameras: boolean,
	HasBioPools: boolean,
	TurretCount: number,
	CycleDoorCount: number,
	LaserCount: number,
	HasSecretVault: boolean,
	HasCrystals: boolean,
}

local SECTOR_THEMES: { [string]: SectorTheme } = {
	Sector1_SafeWing = {
		AngleDeg = 0.0,
		FloorColor = Color3.fromRGB(40, 50, 68),
		WallColor = Color3.fromRGB(54, 66, 90),
		AccentColor = Color3.fromRGB(55, 240, 185),
		StripeColor = Color3.fromRGB(55, 240, 185),
		PadColor = Color3.fromRGB(38, 175, 140),
		HasCameras = false,
		HasBioPools = false,
		TurretCount = 0,
		CycleDoorCount = 0,
		LaserCount = 2,
		HasSecretVault = false,
		HasCrystals = false,
	},
	Sector2_LaserHall = {
		AngleDeg = -38.0,
		FloorColor = Color3.fromRGB(44, 46, 62),
		WallColor = Color3.fromRGB(58, 60, 80),
		AccentColor = Color3.fromRGB(255, 175, 45),
		StripeColor = Color3.fromRGB(255, 170, 40),
		PadColor = Color3.fromRGB(205, 125, 35),
		HasCameras = true,
		HasBioPools = false,
		TurretCount = 0,
		CycleDoorCount = 0,
		LaserCount = 3,
		HasSecretVault = true,
		HasCrystals = false,
	},
	Sector3_BioVault = {
		AngleDeg = 38.0,
		FloorColor = Color3.fromRGB(36, 52, 54),
		WallColor = Color3.fromRGB(48, 68, 70),
		AccentColor = Color3.fromRGB(120, 255, 75),
		StripeColor = Color3.fromRGB(115, 250, 70),
		PadColor = Color3.fromRGB(65, 175, 55),
		HasCameras = true,
		HasBioPools = true,
		TurretCount = 1,
		CycleDoorCount = 0,
		LaserCount = 2,
		HasSecretVault = true,
		HasCrystals = false,
	},
	Sector4_AbyssRift = {
		AngleDeg = -76.0,
		FloorColor = Color3.fromRGB(42, 34, 58),
		WallColor = Color3.fromRGB(58, 44, 78),
		AccentColor = Color3.fromRGB(240, 55, 125),
		StripeColor = Color3.fromRGB(235, 55, 125),
		PadColor = Color3.fromRGB(175, 40, 95),
		HasCameras = true,
		HasBioPools = false,
		TurretCount = 2,
		CycleDoorCount = 2,
		LaserCount = 3,
		HasSecretVault = true,
		HasCrystals = false,
	},
	Sector5_CosmicCore = {
		AngleDeg = 76.0,
		FloorColor = Color3.fromRGB(34, 32, 62),
		WallColor = Color3.fromRGB(48, 44, 86),
		AccentColor = Color3.fromRGB(185, 105, 255),
		StripeColor = Color3.fromRGB(255, 215, 75),
		PadColor = Color3.fromRGB(130, 70, 225),
		HasCameras = true,
		HasBioPools = false,
		TurretCount = 2,
		CycleDoorCount = 1,
		LaserCount = 4,
		HasSecretVault = true,
		HasCrystals = true,
	},
}

local PALETTE = {
	SubDeck = Color3.fromRGB(22, 26, 36),
	HubFloor = Color3.fromRGB(34, 42, 58),
	HubTrim = Color3.fromRGB(72, 86, 114),
	HubCyan = Color3.fromRGB(65, 235, 255),
	BaseFloor = Color3.fromRGB(38, 46, 62),
	BaseAisle = Color3.fromRGB(54, 66, 88),
	BaseWall = Color3.fromRGB(50, 60, 82),
	BaseEmerald = Color3.fromRGB(50, 230, 130),
	LockedSlate = Color3.fromRGB(100, 110, 135),
	ReturnGreen = Color3.fromRGB(65, 240, 155),
	InkDark = Color3.fromRGB(18, 22, 34),
}

export type BuildSummary = {
	BaseCount: number,
	SectorCount: number,
	TeleportPadCount: number,
	CapsuleCount: number,
}

local WorldBuilder = {}

local function dirFromNorth(angleDeg: number): Vector3
	local rad = math.rad(angleDeg)
	return Vector3.new(math.sin(rad), 0, -math.cos(rad))
end

local function formatCompactCash(amount: number): string
	if amount <= 0 then
		return "GRÁTIS"
	elseif amount >= 1_000_000 then
		local m = amount / 1_000_000
		return if math.abs(m - math.round(m)) < 0.05 then string.format("$%dM", math.round(m)) else string.format("$%.1fM", m)
	elseif amount >= 1_000 then
		local k = amount / 1_000
		return if math.abs(k - math.round(k)) < 0.05 then string.format("$%dK", math.round(k)) else string.format("$%.1fK", k)
	end
	return string.format("$%d", amount)
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?,
	transparency: number?,
	shape: Enum.PartType?,
	castShadow: boolean?
): Part
	return WorldBuilderKit.createPart({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = if canCollide ~= nil then canCollide else true,
		Transparency = transparency or 0,
		Shape = shape,
		CastShadow = if castShadow ~= nil then castShadow else (transparency or 0) < 0.5,
		Parent = parent,
	})
end

local function makeVolume(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	local part = makePart(parent, name, size, cf, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, false, 1, nil, false)
	part.CanQuery = false
	part.CanTouch = false
	return part
end

local function ensureHeroAssets(): Folder
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local hero = if assets then assets:FindFirstChild("Hero") else nil
	local needed = { "ContainmentCapsule", "VaultDoor", "LaserEmitter", "SecurityCamera", "SentinelTurret" }
	local missing = hero == nil
	if hero ~= nil then
		for _, name in ipairs(needed) do
			if hero:FindFirstChild(name) == nil then
				missing = true
				break
			end
		end
	end
	if missing then
		local loaderMod = Shared:WaitForChild("BlenderMeshLoader") :: ModuleScript
		local loader = require(loaderMod) :: { EnsureAssetsLoaded: () -> Folder }
		assets = loader.EnsureAssetsLoaded()
		hero = (assets :: Folder):WaitForChild("Hero")
	end
	assert(hero ~= nil and hero:IsA("Folder"), "ReplicatedStorage/Assets/Hero missing after EnsureAssetsLoaded")
	return hero
end

local function cloneHeroAsset(heroFolder: Folder, assetName: string): Model
	local template = heroFolder:FindFirstChild(assetName)
	assert(template ~= nil and template:IsA("Model"), `Missing Hero template: {assetName}`)
	local cloned = template:Clone()
	if not CollectionService:HasTag(cloned, HYDRATE_TAG) then
		CollectionService:AddTag(cloned, HYDRATE_TAG)
	end
	return cloned
end

local function createPointLight(parent: Instance, color: Color3, brightness: number, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = parent
	return light
end

local function createTextLabel(
	parent: Instance,
	name: string,
	text: string,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	strokeColor: Color3?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Position = pos
	lbl.Size = size
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextScaled = true
	lbl.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor or Color3.fromRGB(12, 16, 26)
	stroke.Thickness = 3
	stroke.Parent = lbl
	return lbl
end

local function styleBoardFrame(frame: Frame, accentColor: Color3, cornerRadius: number)
	frame.BackgroundColor3 = PALETTE.InkDark
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, cornerRadius)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = accentColor
	stroke.Thickness = 4
	stroke.Parent = frame
end

local function createSignBoard(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	face: Enum.NormalId,
	canvasSize: Vector2,
	accentColor: Color3,
	cornerRadius: number
): (Part, Frame)
	local board = makePart(parent, name, size, cf, PALETTE.InkDark, Enum.Material.SmoothPlastic, false)
	local gui = Instance.new("SurfaceGui")
	gui.Name = `{name}Gui`
	gui.Face = face
	gui.CanvasSize = canvasSize
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.LightInfluence = 0.15
	gui.Parent = board

	local bg = Instance.new("Frame")
	bg.Name = "BoardFrame"
	bg.Size = UDim2.fromScale(1, 1)
	bg.Parent = gui
	styleBoardFrame(bg, accentColor, cornerRadius)
	return board, bg
end

local function applyFacilityLighting()
	AtmospherePresets.apply("CleanStudio")

	Lighting.ClockTime = 17.4
	Lighting.Brightness = 1.75
	Lighting.Ambient = Color3.fromRGB(62, 68, 90)
	Lighting.OutdoorAmbient = Color3.fromRGB(84, 94, 122)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 248, 238)
	Lighting.ColorShift_Bottom = Color3.fromRGB(38, 46, 68)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.9
	Lighting.ExposureCompensation = 0.05

	local atmo = Lighting:FindFirstChild("MasterAtmosphere")
	if atmo and atmo:IsA("Atmosphere") then
		atmo.Density = 0.14
		atmo.Offset = 0.18
		atmo.Color = Color3.fromRGB(135, 160, 205)
		atmo.Decay = Color3.fromRGB(52, 66, 102)
		atmo.Glare = 0.08
		atmo.Haze = 0.55
	end

	local bloom = Lighting:FindFirstChild("MasterBloom")
	if bloom and bloom:IsA("BloomEffect") then
		bloom.Enabled = true
		bloom.Intensity = 0.5
		bloom.Size = 24
		bloom.Threshold = 1.25
	end

	local cc = Lighting:FindFirstChild("MasterColorCorrection")
	if cc and cc:IsA("ColorCorrectionEffect") then
		cc.Enabled = true
		cc.Brightness = 0.01
		cc.Contrast = 0.16
		cc.Saturation = 0.22
		cc.TintColor = Color3.fromRGB(248, 250, 255)
	end
end

local function buildSubDeck(facilityFolder: Folder)
	local deckFolder = Instance.new("Folder")
	deckFolder.Name = "FacilitySubDeck"

	-- Circular industrial sub-deck strictly 2 studs below walkable Y=0 floors (zero z-fighting)
	makePart(deckFolder, "SubDeckFloor", Vector3.new(2, 396, 396), CFrame.new(0, -3.0, 0) * CFrame.Angles(0, 0, math.rad(90)), PALETTE.SubDeck, Enum.Material.Metal, true, 0, Enum.PartType.Cylinder)

	local ringSegments = 32
	local ringRadius = 194
	local segLen = (2 * math.pi * ringRadius) / ringSegments
	for i = 0, ringSegments - 1 do
		local pos = dirFromNorth((i / ringSegments) * 360) * ringRadius + Vector3.new(0, -1.85, 0)
		makePart(deckFolder, `PerimeterTrim_{i + 1}`, Vector3.new(segLen + 0.8, 0.35, 1.4), CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), PALETTE.HubTrim, Enum.Material.SmoothPlastic, false)
	end

	deckFolder.Parent = facilityFolder
end

local function buildHub(): Folder
	local hub = Instance.new("Folder")
	hub.Name = "Hub"

	-- Circular main Hub floor (top surface strictly at Y = 0)
	makePart(hub, "HubFloor", Vector3.new(2.0, HUB_RADIUS * 2 + 0.4, HUB_RADIUS * 2 + 0.4), CFrame.new(0, -1.0, 0) * CFrame.Angles(0, 0, math.rad(90)), PALETTE.HubFloor, Enum.Material.SmoothPlastic, true, 0, Enum.PartType.Cylinder)

	local innerRingSegs = 24
	local innerR = 12.5
	local innerSegLen = (2 * math.pi * innerR) / innerRingSegs
	for i = 0, innerRingSegs - 1 do
		local pos = dirFromNorth((i / innerRingSegs) * 360) * innerR + Vector3.new(0, 0.03, 0)
		makePart(hub, `InnerRing_{i + 1}`, Vector3.new(innerSegLen + 0.3, 0.06, 0.65), CFrame.lookAt(pos, Vector3.new(0, 0.03, 0)), PALETTE.HubCyan, Enum.Material.Neon, false)
	end

	-- Guide Stripes to all 5 Sectors + 6 Bases
	local stripesFolder = Instance.new("Folder")
	stripesFolder.Name = "GuideStripes"
	stripesFolder.Parent = hub

	local stripeLen = (HUB_RADIUS - 0.5) - 13.0
	local stripeMidR = (13.0 + HUB_RADIUS - 0.5) * 0.5

	for _, sector in ipairs(SectorsConfig.List) do
		local theme = SECTOR_THEMES[sector.Id]
		if theme then
			local dir = dirFromNorth(theme.AngleDeg)
			local laneCF = CFrame.lookAt(dir * stripeMidR, dir * (stripeMidR + 10))
			makePart(stripesFolder, `SectorStripe_{sector.Id}`, Vector3.new(2.0, 0.06, stripeLen), laneCF * CFrame.new(0, 0.03, 0), theme.StripeColor, Enum.Material.Neon, false)
			for _, side in ipairs({ -1, 1 }) do
				makePart(stripesFolder, `SectorStripeRail_{sector.Id}`, Vector3.new(0.45, 0.1, stripeLen), laneCF * CFrame.new(side * 1.25, 0.05, 0), PALETTE.HubTrim, Enum.Material.Metal, false)
			end
		end
	end

	for idx, angleDeg in ipairs(BASE_ANGLES_DEG) do
		local dir = dirFromNorth(angleDeg)
		local laneCF = CFrame.lookAt(dir * stripeMidR, dir * (stripeMidR + 10))
		makePart(stripesFolder, `BaseStripe_{idx}`, Vector3.new(1.3, 0.05, stripeLen), laneCF * CFrame.new(0, 0.025, 0), PALETTE.BaseEmerald, Enum.Material.Neon, false)
	end

	-- Central low-profile Info Kiosk (keeps sightlines open to 14-stud VaultDoors)
	local kiosk = Instance.new("Model")
	kiosk.Name = "InfoKiosk"
	local kioskBase = makePart(kiosk, "KioskPlinth", Vector3.new(1.2, 8.2, 8.2), CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)), PALETTE.HubTrim, Enum.Material.Metal, true, 0, Enum.PartType.Cylinder)
	kiosk.PrimaryPart = kioskBase
	makePart(kiosk, "KioskCoreColumn", Vector3.new(3.4, 4.4, 3.4), CFrame.new(0, 3.4, 0), Color3.fromRGB(40, 48, 68), Enum.Material.SmoothPlastic, true)
	local crystalCap = makePart(kiosk, "KioskBeacon", Vector3.new(2.2, 1.8, 2.2), CFrame.new(0, 6.9, 0) * CFrame.Angles(math.rad(35), math.rad(45), 0), PALETTE.HubCyan, Enum.Material.Neon, false)
	createPointLight(crystalCap, Color3.fromRGB(160, 235, 255), 1.6, 60)

	for _, faceSide in ipairs({ -1, 1 }) do
		local bName = if faceSide > 0 then "KioskBoardSouth" else "KioskBoardNorth"
		local boardCF = CFrame.lookAt(Vector3.new(0, 3.8, faceSide * 1.88), Vector3.new(0, 3.8, faceSide * 10))
		local _, bg = createSignBoard(kiosk, bName, Vector3.new(5.6, 2.8, 0.35), boardCF, Enum.NormalId.Front, Vector2.new(560, 280), PALETTE.HubCyan, 16)
		createTextLabel(bg, "TitleLabel", "COFRE DE ANOMALIAS", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.28), PALETTE.HubCyan)
		createTextLabel(bg, "Step1Label", "1. INVADA OS SETORES  •  2. CAPTURE ANOMALIAS", UDim2.fromScale(0.05, 0.40), UDim2.fromScale(0.9, 0.24), Color3.fromRGB(255, 255, 255))
		createTextLabel(bg, "Step2Label", "3. FUJA PELA SAÍDA  •  4. CONTENHA NA BASE!", UDim2.fromScale(0.05, 0.66), UDim2.fromScale(0.9, 0.24), PALETTE.BaseEmerald)
	end
	kiosk.Parent = hub

	-- Tech Pillars & narrow gap piers strictly centered in dead gaps between Sectors/Bases
	-- (keeps 100% unobstructed clearance on every Sector ReturnCorridor mouth)
	local pillarsFolder = Instance.new("Folder")
	pillarsFolder.Name = "TechPillars"
	pillarsFolder.Parent = hub

	for idx, ang in ipairs({ -94.25, -57.25, -19.25, 18.75, 56.75, 94.0, 122.4, 151.2, 180.0, 208.8, 237.6 }) do
		local dir = dirFromNorth(ang)
		local pCF = CFrame.lookAt(dir * (HUB_RADIUS + 0.2), Vector3.new(0, 0, 0))
		makePart(pillarsFolder, `PillarPlinth_{idx}`, Vector3.new(1.8, 1.4, 2.2), pCF * CFrame.new(0, 0.7, 0), PALETTE.HubTrim, Enum.Material.Metal, true)
		local col = makePart(pillarsFolder, `PillarShaft_{idx}`, Vector3.new(1.4, 23.0, 1.8), pCF * CFrame.new(0, 12.9, 0), Color3.fromRGB(48, 58, 78), Enum.Material.SmoothPlastic, true)
		makePart(pillarsFolder, `PillarStrip_{idx}`, Vector3.new(0.38, 20.0, 0.3), pCF * CFrame.new(0, 12.5, -0.95), PALETTE.HubCyan, Enum.Material.Neon, false)
		makePart(pillarsFolder, `RoofStrut_{idx}`, Vector3.new(1.5, 1.4, 14.5), CFrame.lookAt(dir * 41.8 + Vector3.new(0, 25.0, 0), Vector3.new(0, 25.0, 0)), Color3.fromRGB(46, 56, 76), Enum.Material.Metal, false)
		-- Narrow exterior gap pier behind pillar sealing sightlines without touching any return mouth
		local curtainW = if math.abs(ang) < 80 then 4.2 else 2.2
		makePart(pillarsFolder, `PerimeterCurtain_{idx}`, Vector3.new(curtainW, 14.0, 1.4), CFrame.lookAt(dir * (HUB_RADIUS + 2.2) + Vector3.new(0, 7.0, 0), Vector3.new(0, 7.0, 0)), Color3.fromRGB(36, 44, 62), Enum.Material.SmoothPlastic, true)
		if idx % 2 == 1 then
			createPointLight(col, Color3.fromRGB(175, 225, 255), 1.15, 55)
		end
	end

	local ceilingRing = Instance.new("Model")
	ceilingRing.Name = "CeilingRing"
	local ringSegs = 24
	local ringR = 35.0
	local ringSegLen = (2 * math.pi * ringR) / ringSegs
	for i = 0, ringSegs - 1 do
		local segPos = dirFromNorth((i / ringSegs) * 360) * ringR + Vector3.new(0, 25.2, 0)
		local segCF = CFrame.lookAt(segPos, Vector3.new(0, 25.2, 0))
		local beam = makePart(ceilingRing, `CeilingBeam_{i + 1}`, Vector3.new(ringSegLen + 1.0, 1.6, 2.8), segCF, Color3.fromRGB(44, 54, 74), Enum.Material.Metal, false)
		makePart(ceilingRing, `CeilingGlow_{i + 1}`, Vector3.new(ringSegLen + 0.6, 0.35, 1.0), segCF * CFrame.new(0, -0.9, 0), PALETTE.HubCyan, Enum.Material.Neon, false)
		if i % 4 == 0 then
			createPointLight(beam, Color3.fromRGB(205, 232, 255), 1.4, 65)
		end
	end
	ceilingRing.Parent = hub

	local ftueAnchor = makeVolume(hub, "FTUEAnchor", Vector3.new(2, 2, 2), CFrame.new(2.5, 1.5, -(SECTOR_FRONT_RADIUS - 2.0)))
	ftueAnchor:SetAttribute("Role", "FTUEAnchor")

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SpawnLocation"
	spawnLoc.Size = Vector3.new(8, 0.5, 8)
	spawnLoc.CFrame = CFrame.lookAt(Vector3.new(0, 0.25, 20), Vector3.new(0, 0.25, -48))
	spawnLoc.Anchored = true
	spawnLoc.CanCollide = true
	spawnLoc.Material = Enum.Material.SmoothPlastic
	spawnLoc.Color = Color3.fromRGB(44, 56, 78)
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.BottomSurface = Enum.SurfaceType.Smooth
	spawnLoc.Duration = 0
	spawnLoc.Neutral = true
	spawnLoc.Enabled = true
	spawnLoc.Parent = hub
	makePart(hub, "SpawnPadRim", Vector3.new(8.6, 0.2, 8.6), CFrame.new(0, 0.1, 20), PALETTE.HubCyan, Enum.Material.Neon, false)

	return hub
end

local function buildTeleportPads(): Folder
	local padsFolder = Instance.new("Folder")
	padsFolder.Name = "TeleportPads"

	local padAngles = { -68.0, -34.0, 0.0, 34.0, 68.0 }
	local orderedByAngle = {
		SectorsConfig.ById["Sector4_AbyssRift"],
		SectorsConfig.ById["Sector2_LaserHall"],
		SectorsConfig.ById["Sector1_SafeWing"],
		SectorsConfig.ById["Sector3_BioVault"],
		SectorsConfig.ById["Sector5_CosmicCore"],
	}

	for idx, sector in ipairs(orderedByAngle) do
		local theme = SECTOR_THEMES[sector.Id]
		local pos = dirFromNorth(padAngles[idx]) * 21.0

		local padModel = Instance.new("Model")
		padModel.Name = sector.Id
		padModel:SetAttribute("SectorId", sector.Id)
		padModel:SetAttribute("SectorIndex", sector.Index)
		padModel:SetAttribute("UnlockCost", sector.UnlockCost)
		padModel:SetAttribute("RequiredRebirths", sector.RequiredRebirths)

		makePart(padModel, "PadRing", Vector3.new(0.32, 7.6, 7.6), CFrame.new(pos + Vector3.new(0, 0.16, 0)) * CFrame.Angles(0, 0, math.rad(90)), theme.AccentColor, Enum.Material.Neon, false, 0, Enum.PartType.Cylinder)
		local core = makePart(padModel, "PadCore", Vector3.new(0.42, 6.2, 6.2), CFrame.new(pos + Vector3.new(0, 0.21, 0)) * CFrame.Angles(0, 0, math.rad(90)), theme.PadColor, Enum.Material.SmoothPlastic, true, 0, Enum.PartType.Cylinder)
		core:SetAttribute("SectorId", sector.Id)
		core:SetAttribute("SectorIndex", sector.Index)
		padModel.PrimaryPart = core
		createPointLight(core, theme.AccentColor, 1.0, 16)

		local costText = formatCompactCash(sector.UnlockCost)
		if sector.RequiredRebirths > 0 then
			costText = `{costText} • {sector.RequiredRebirths}R`
		end

		local bb = Instance.new("BillboardGui")
		bb.Name = "PadBillboard"
		bb.Size = UDim2.fromScale(6.2, 1.85)
		bb.StudsOffset = Vector3.new(0, 2.5, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 58
		bb.Adornee = core
		bb.Parent = core

		local bbFrame = Instance.new("Frame")
		bbFrame.Size = UDim2.fromScale(1, 1)
		bbFrame.Parent = bb
		styleBoardFrame(bbFrame, theme.AccentColor, 12)
		createTextLabel(bbFrame, "SectorName", `TP: {sector.DisplayName}`, UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.48), Color3.fromRGB(255, 255, 255))
		createTextLabel(bbFrame, "SectorCost", costText, UDim2.fromScale(0.05, 0.56), UDim2.fromScale(0.9, 0.36), theme.AccentColor)

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TeleportPrompt"
		prompt.ActionText = "Teleportar"
		prompt.ObjectText = sector.DisplayName
		prompt.MaxActivationDistance = 9
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.Parent = core

		padModel.Parent = padsFolder
	end

	return padsFolder
end

local function buildBase(baseIndex: number, angleDeg: number, heroFolder: Folder): Model
	local baseModel = Instance.new("Model")
	baseModel.Name = `Base_{baseIndex}`
	baseModel:SetAttribute("BaseIndex", baseIndex)

	local outwardDir = dirFromNorth(angleDeg)
	local baseFrame = CFrame.lookAt(outwardDir * BASE_FRONT_RADIUS, outwardDir * (BASE_FRONT_RADIUS + 10))

	-- Floor + Threshold Apron + Aisle
	makePart(baseModel, "BaseThresholdApron", Vector3.new(21.4, 2.0, 3.0), baseFrame * CFrame.new(0, -1.04, 0.2), PALETTE.BaseFloor, Enum.Material.SmoothPlastic, true)
	makePart(baseModel, "BaseFloor", Vector3.new(22.0, 2.0, BASE_LENGTH), baseFrame * CFrame.new(0, -1.0, -(BASE_LENGTH * 0.5 + 0.5)), PALETTE.BaseFloor, Enum.Material.SmoothPlastic, true)
	makePart(baseModel, "AisleRunner", Vector3.new(8.2, 0.08, BASE_LENGTH - 2.0), baseFrame * CFrame.new(0, 0.04, -(BASE_LENGTH * 0.5)), PALETTE.BaseAisle, Enum.Material.SmoothPlastic, false)
	for _, side in ipairs({ -1, 1 }) do
		makePart(baseModel, "AisleNeonRail", Vector3.new(0.32, 0.1, BASE_LENGTH - 3.0), baseFrame * CFrame.new(side * 4.25, 0.05, -(BASE_LENGTH * 0.5)), PALETTE.BaseEmerald, Enum.Material.Neon, false)
		local wall = makePart(baseModel, if side < 0 then "LeftWall" else "RightWall", Vector3.new(1.2, 13.5, BASE_LENGTH - 1.0), baseFrame * CFrame.new(side * 10.4, 6.75, -(BASE_LENGTH * 0.5 + 0.5)), PALETTE.BaseWall, Enum.Material.SmoothPlastic, true)
		makePart(wall, "WallNeonTrim", Vector3.new(0.18, 0.4, BASE_LENGTH - 4.0), baseFrame * CFrame.new(side * 9.72, 9.6, -(BASE_LENGTH * 0.5 + 0.5)), PALETTE.HubCyan, Enum.Material.Neon, false)
		makePart(baseModel, "PortalPillar", Vector3.new(2.8, 13.5, 2.4), baseFrame * CFrame.new(side * 9.6, 6.75, -1.2), Color3.fromRGB(62, 74, 98), Enum.Material.Metal, true)
	end

	makePart(baseModel, "BackWall", Vector3.new(22.0, 14.0, 1.5), baseFrame * CFrame.new(0, 7.0, -(BASE_LENGTH + 0.2)), PALETTE.BaseWall, Enum.Material.SmoothPlastic, true)
	makePart(baseModel, "BackCrest", Vector3.new(10.0, 2.2, 0.3), baseFrame * CFrame.new(0, 8.0, -(BASE_LENGTH - 0.68)), PALETTE.BaseEmerald, Enum.Material.Neon, false)
	makePart(baseModel, "PortalHeader", Vector3.new(22.0, 3.6, 2.6), baseFrame * CFrame.new(0, 12.2, -1.2), Color3.fromRGB(54, 66, 90), Enum.Material.Metal, true)

	for idx, gz in ipairs({ 14, 26, 38, 50, 62 }) do
		local beam = makePart(baseModel, `GantryArch_{idx}`, Vector3.new(19.6, 1.1, 1.6), baseFrame * CFrame.new(0, 12.9, -gz), Color3.fromRGB(44, 54, 76), Enum.Material.Metal, false)
		makePart(baseModel, `GantryLight_{idx}`, Vector3.new(14.0, 0.25, 0.7), baseFrame * CFrame.new(0, 12.24, -gz), Color3.fromRGB(190, 245, 255), Enum.Material.Neon, false)
		if idx == 1 or idx == 3 or idx == 5 then
			createPointLight(beam, Color3.fromRGB(200, 240, 255), 1.5, 44)
		end
	end
	-- Sleek dark roof wings flanking a central tinted skylight strip
	for _, side in ipairs({ -1, 1 }) do
		makePart(baseModel, if side < 0 then "BaseRoofLeft" else "BaseRoofRight", Vector3.new(6.8, 0.8, BASE_LENGTH - 2.0), baseFrame * CFrame.new(side * 7.6, 13.7, -(BASE_LENGTH * 0.5 + 0.5)), Color3.fromRGB(36, 44, 62), Enum.Material.Metal, true)
	end
	makePart(baseModel, "BaseSkylight", Vector3.new(8.4, 0.35, BASE_LENGTH - 2.0), baseFrame * CFrame.new(0, 13.8, -(BASE_LENGTH * 0.5 + 0.5)), Color3.fromRGB(130, 210, 255), Enum.Material.Glass, true, 0.55, nil, false)

	-- FacadeSign facing Hub
	local facadePos = (baseFrame * CFrame.new(0, 12.2, 0.35)).Position
	local _, fFrame = createSignBoard(baseModel, "FacadeSign", Vector3.new(14.8, 4.0, 0.5), CFrame.lookAt(facadePos, Vector3.new(0, facadePos.Y, 0)), Enum.NormalId.Front, Vector2.new(740, 200), PALETTE.BaseEmerald, 14)
	createTextLabel(fFrame, "OwnerLabel", `BASE #{baseIndex} — DISPONÍVEL`, UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.38), Color3.fromRGB(255, 255, 255))
	createTextLabel(fFrame, "IncomeLabel", "$0 / seg", UDim2.fromScale(0.05, 0.48), UDim2.fromScale(0.45, 0.42), PALETTE.BaseEmerald)
	createTextLabel(fFrame, "RebirthLabel", "0 Rebirths", UDim2.fromScale(0.52, 0.48), UDim2.fromScale(0.43, 0.42), Color3.fromRGB(255, 210, 65))

	-- CollectPad
	local collectPos = (baseFrame * CFrame.new(0, 0.14, -4.0)).Position
	local collectPad = makePart(baseModel, "CollectPad", Vector3.new(6.8, 0.26, 4.2), CFrame.lookAt(collectPos, Vector3.new(0, collectPos.Y, 0)), PALETTE.BaseEmerald, Enum.Material.Neon, true)
	collectPad:SetAttribute("BaseIndex", baseIndex)
	createPointLight(collectPad, PALETTE.BaseEmerald, 1.1, 16)
	makePart(collectPad, "CollectPadRim", Vector3.new(7.4, 0.16, 4.8), baseFrame * CFrame.new(0, 0.08, -4.0), Color3.fromRGB(28, 36, 50), Enum.Material.Metal, false)

	local collectSGui = Instance.new("SurfaceGui")
	collectSGui.Name = "CollectSurfaceGui"
	collectSGui.Face = Enum.NormalId.Top
	collectSGui.CanvasSize = Vector2.new(340, 210)
	collectSGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	collectSGui.Parent = collectPad
	createTextLabel(collectSGui, "CollectTitle", "COLETAR TUDO", UDim2.fromScale(0.05, 0.15), UDim2.fromScale(0.9, 0.7), Color3.fromRGB(255, 255, 255))

	local collectBB = Instance.new("BillboardGui")
	collectBB.Name = "CollectBillboard"
	collectBB.Size = UDim2.fromScale(5.6, 1.5)
	collectBB.StudsOffset = Vector3.new(0, 2.8, 0)
	collectBB.MaxDistance = 42
	collectBB.Adornee = collectPad
	collectBB.Parent = collectPad
	local cbbFrame = Instance.new("Frame")
	cbbFrame.Size = UDim2.fromScale(1, 1)
	cbbFrame.Parent = collectBB
	styleBoardFrame(cbbFrame, PALETTE.BaseEmerald, 10)
	createTextLabel(cbbFrame, "CollectLabel", "COLETAR TUDO", UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), PALETTE.BaseEmerald)

	local collectPrompt = Instance.new("ProximityPrompt")
	collectPrompt.Name = "CollectPrompt"
	collectPrompt.ActionText = "Coletar Tudo"
	collectPrompt.ObjectText = `Base #{baseIndex}`
	collectPrompt.MaxActivationDistance = 9
	collectPrompt.HoldDuration = 0
	collectPrompt.RequiresLineOfSight = false
	collectPrompt.Parent = collectPad

	local spawnPos = (baseFrame * CFrame.new(0, 0.5, -8.5)).Position
	local spawnPoint = makeVolume(baseModel, "SpawnPoint", Vector3.new(3, 1, 3), CFrame.lookAt(spawnPos, Vector3.new(0, spawnPos.Y, 0)))
	spawnPoint:SetAttribute("BaseIndex", baseIndex)

	local safeZone = makeVolume(baseModel, "SafeZoneVolume", Vector3.new(20.5, 16.0, BASE_LENGTH - 1.0), baseFrame * CFrame.new(0, 8.0, -(BASE_LENGTH * 0.5)))
	safeZone:SetAttribute("BaseIndex", baseIndex)

	-- 18 Capsules in 2 rows
	local capsulesFolder = Instance.new("Folder")
	capsulesFolder.Name = "Capsules"
	capsulesFolder.Parent = baseModel

	for slotIndex = 1, 18 do
		local rowIndex = math.ceil(slotIndex / 2)
		local localX = if (slotIndex % 2) == 1 then -7.2 else 7.2
		local localZ = -(13.5 + (rowIndex - 1) * 6.0)
		local capWorldPos = (baseFrame * CFrame.new(localX, 0, localZ)).Position
		local aisleTarget = (baseFrame * CFrame.new(0, 0, localZ)).Position

		local capsule = cloneHeroAsset(heroFolder, "ContainmentCapsule")
		capsule.Name = `Capsule_{slotIndex}`
		capsule:SetAttribute("SlotIndex", slotIndex)
		capsule:SetAttribute("BaseIndex", baseIndex)
		capsule:SetAttribute("UnlockedByDefault", slotIndex <= 4)
		capsule:SetAttribute("Locked", slotIndex > 4)
		capsule:PivotTo(CFrame.lookAt(capWorldPos, aisleTarget))

		-- Sleek circular recessed pedestal pad mounted cleanly inside capsule model (keeps Capsules children == 18)
		makePart(capsule, "BasePedestalPad", Vector3.new(0.14, 5.4, 5.4), CFrame.new(capWorldPos + Vector3.new(0, 0.07, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(28, 34, 48), Enum.Material.Metal, false, 0, Enum.PartType.Cylinder)

		local statusRing = capsule:FindFirstChild("StatusRing")
		local glassDome = capsule:FindFirstChild("GlassDome")
		local emissive = capsule:FindFirstChild("Emissive")
		local anchorPart = capsule:FindFirstChild("AnchorPart")

		if statusRing and statusRing:IsA("BasePart") then
			statusRing.Color = if slotIndex <= 4 then PALETTE.BaseEmerald else PALETTE.LockedSlate
		end
		if glassDome and glassDome:IsA("BasePart") then
			glassDome.Transparency = if slotIndex <= 4 then 0.72 else 0.86
		end
		if emissive and emissive:IsA("BasePart") then
			emissive.Color = if slotIndex <= 4 then Color3.fromRGB(70, 235, 255) else Color3.fromRGB(95, 105, 130)
		end

		if anchorPart and anchorPart:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "CapsulePrompt"
			prompt.ActionText = if slotIndex <= 4 then "Depositar / Gerenciar" else "Desbloquear Cápsula"
			prompt.ObjectText = `Cápsula #{slotIndex}`
			prompt.MaxActivationDistance = 10
			prompt.HoldDuration = 0
			prompt.RequiresLineOfSight = false
			prompt.Parent = anchorPart
		end

		capsule.Parent = capsulesFolder
	end

	return baseModel
end

local function buildLaserHazard(
	hazardFolder: Folder,
	heroFolder: Folder,
	sectorFrame: CFrame,
	index: number,
	localZ: number,
	accentColor: Color3,
	moving: boolean
)
	local model = Instance.new("Model")
	model.Name = `LaserHazard_{index}`
	model:SetAttribute("HazardType", "Laser")
	model:SetAttribute("LaserIndex", index)
	model:SetAttribute("CyclePeriod", if moving then 3.2 else 4.0)
	model:SetAttribute("ActiveDuration", if moving then 2.4 else 2.2)
	model:SetAttribute("MoveAmplitude", if moving then 5.5 else 0)
	model:SetAttribute("MoveSpeed", if moving then 1.6 else 0)

	local leftX, rightX = -4.2, 12.2
	local leftPos = (sectorFrame * CFrame.new(leftX, 0, localZ)).Position
	local rightPos = (sectorFrame * CFrame.new(rightX, 0, localZ)).Position

	for _, pair in ipairs({
		{ name = "EmitterA", pos = leftPos, target = rightPos },
		{ name = "EmitterB", pos = rightPos, target = leftPos },
	}) do
		local emitter = cloneHeroAsset(heroFolder, "LaserEmitter")
		emitter.Name = pair.name
		emitter:PivotTo(CFrame.lookAt(pair.pos, pair.target))
		local em = emitter:FindFirstChild("Emissive")
		if em and em:IsA("BasePart") then
			em.Color = Color3.fromRGB(255, 55, 75)
		end
		emitter.Parent = model
	end

	local nozzleA = (sectorFrame * CFrame.new(leftX + 0.84, 3.10, localZ)).Position
	local nozzleB = (sectorFrame * CFrame.new(rightX - 0.84, 3.10, localZ)).Position
	local span = (nozzleB - nozzleA).Magnitude

	local beamPart = makePart(model, "BeamPart", Vector3.new(0.3, 0.3, span), CFrame.lookAt((nozzleA + nozzleB) * 0.5, nozzleB), Color3.fromRGB(255, 45, 75), Enum.Material.Neon, false, 0, nil, false)
	beamPart:SetAttribute("HazardType", "Laser")
	beamPart:SetAttribute("LaserIndex", index)
	beamPart:SetAttribute("SectorAccent", accentColor:ToHex())

	-- Floor laser warning strip directly underneath beam
	makePart(model, "LaserFloorWarning", Vector3.new(0.9, 0.06, span), sectorFrame * CFrame.new((leftX + rightX) * 0.5, 0.03, localZ) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(160, 40, 58), Enum.Material.SmoothPlastic, false)

	local ref = Instance.new("ObjectValue")
	ref.Name = "BeamPartRef"
	ref.Value = beamPart
	ref.Parent = model

	model.PrimaryPart = beamPart
	model.Parent = hazardFolder
end

local function buildSectorShell(sectorModel: Model, sectorFrame: CFrame, theme: SectorTheme)
	makePart(sectorModel, "SectorThresholdApron", Vector3.new(27.0, 2.0, 3.2), sectorFrame * CFrame.new(-1.0, -1.04, 0.3), theme.FloorColor, Enum.Material.SmoothPlastic, true)
	makePart(sectorModel, "VestibuleFloor", Vector3.new(28.0, 2.0, 14.0), sectorFrame * CFrame.new(-0.5, -1.0, -7.8), theme.FloorColor, Enum.Material.SmoothPlastic, true)
	makePart(sectorModel, "SectorFloor", Vector3.new(30.0, 2.0, SECTOR_LENGTH - 12.0), sectorFrame * CFrame.new(0.0, -1.0, -(14.0 + (SECTOR_LENGTH - 12.0) * 0.5)), theme.FloorColor, Enum.Material.SmoothPlastic, true)
	makePart(sectorModel, "ReturnLaneStripe", Vector3.new(2.2, 0.08, SECTOR_LENGTH - 6.0), sectorFrame * CFrame.new(-10.0, 0.04, -(SECTOR_LENGTH * 0.5)), PALETTE.ReturnGreen, Enum.Material.Neon, false)

	makePart(sectorModel, "LeftOuterWall", Vector3.new(1.0, 16.5, SECTOR_LENGTH), sectorFrame * CFrame.new(-14.35, 8.25, -(SECTOR_LENGTH * 0.5 + 0.5)), theme.WallColor, Enum.Material.SmoothPlastic, true)
	makePart(sectorModel, "LeftWallNeon", Vector3.new(0.2, 0.45, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(-13.75, 10.2, -(SECTOR_LENGTH * 0.5 + 0.5)), PALETTE.ReturnGreen, Enum.Material.Neon, false)

	if theme.HasSecretVault then
		-- Exact non-overlapping wall segments framing SecretDoor alcove at Z = -74.0 .. -88.0
		makePart(sectorModel, "RightOuterWallFront", Vector3.new(1.2, 16.5, 73.5), sectorFrame * CFrame.new(13.9, 8.25, -37.25), theme.WallColor, Enum.Material.SmoothPlastic, true)
		makePart(sectorModel, "RightOuterWallBack", Vector3.new(1.2, 16.5, 42.5), sectorFrame * CFrame.new(13.9, 8.25, -109.25), theme.WallColor, Enum.Material.SmoothPlastic, true)
		makePart(sectorModel, "RightAlcoveHeader", Vector3.new(1.2, 6.5, 14.0), sectorFrame * CFrame.new(13.9, 13.25, -81.0), theme.WallColor, Enum.Material.SmoothPlastic, true)
		makePart(sectorModel, "RightWallNeonFront", Vector3.new(0.2, 0.45, 71.0), sectorFrame * CFrame.new(13.2, 9.8, -38.0), theme.AccentColor, Enum.Material.Neon, false)
		makePart(sectorModel, "RightWallNeonBack", Vector3.new(0.2, 0.45, 40.0), sectorFrame * CFrame.new(13.2, 9.8, -108.5), theme.AccentColor, Enum.Material.Neon, false)
		makePart(sectorModel, "RightWallNeonHeader", Vector3.new(0.2, 0.4, 14.0), sectorFrame * CFrame.new(13.2, 10.6, -81.0), Color3.fromRGB(255, 65, 85), Enum.Material.Neon, false)
	else
		makePart(sectorModel, "RightOuterWall", Vector3.new(1.2, 16.5, SECTOR_LENGTH), sectorFrame * CFrame.new(13.9, 8.25, -(SECTOR_LENGTH * 0.5 + 0.5)), theme.WallColor, Enum.Material.SmoothPlastic, true)
		makePart(sectorModel, "RightWallNeon", Vector3.new(0.2, 0.45, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(13.2, 9.8, -(SECTOR_LENGTH * 0.5 + 0.5)), theme.AccentColor, Enum.Material.Neon, false)
	end
	makePart(sectorModel, "BackWall", Vector3.new(29.2, 16.5, 1.5), sectorFrame * CFrame.new(0.0, 8.25, -(SECTOR_LENGTH + 0.5)), theme.WallColor, Enum.Material.SmoothPlastic, true)

	for _, seg in ipairs({ { name = "Divider1", z0 = 2.0, z1 = 58.0 }, { name = "Divider2", z0 = 68.0, z1 = 114.0 } }) do
		local len = seg.z1 - seg.z0
		local mid = (seg.z0 + seg.z1) * 0.5
		makePart(sectorModel, `{seg.name}_Base`, Vector3.new(0.8, 4.4, len), sectorFrame * CFrame.new(-5.85, 2.2, -mid), theme.WallColor, Enum.Material.Metal, true)
		makePart(sectorModel, `{seg.name}_Glass`, Vector3.new(0.3, 5.2, len), sectorFrame * CFrame.new(-5.85, 7.0, -mid), Color3.fromRGB(165, 235, 255), Enum.Material.Glass, true, 0.68, nil, false)
	end

	makePart(sectorModel, "FacadePillarBetween", Vector3.new(2.2, 14.2, 2.8), sectorFrame * CFrame.new(-4.6, 7.1, -0.8), theme.WallColor, Enum.Material.Metal, true)
	makePart(sectorModel, "FacadePillarRight", Vector3.new(5.6, 14.2, 2.8), sectorFrame * CFrame.new(11.3, 7.1, -0.8), theme.WallColor, Enum.Material.Metal, true)
	local returnHeader = makePart(sectorModel, "ReturnExitHeader", Vector3.new(8.8, 4.0, 2.8), sectorFrame * CFrame.new(-10.0, 12.2, -0.8), theme.WallColor, Enum.Material.Metal, true)
	-- Flush-aligned with ReturnExitHeader (Front face points +Z_sector into Hub, zero header clipping)
	local exitSignCF = sectorFrame * CFrame.new(-10.0, 12.2, 0.85) * CFrame.Angles(0, math.pi, 0)
	local _, exitBg = createSignBoard(returnHeader, "ReturnExitSign", Vector3.new(7.2, 2.4, 0.35), exitSignCF, Enum.NormalId.Front, Vector2.new(360, 120), PALETTE.ReturnGreen, 10)
	createTextLabel(exitBg, "ExitLabel", "SAÍDA -> HUB", UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), PALETTE.ReturnGreen)

	for idx, rz in ipairs({ 20, 44, 68, 92, 116 }) do
		local rib = makePart(sectorModel, `CeilingRib_{idx}`, Vector3.new(27.0, 1.4, 2.0), sectorFrame * CFrame.new(0, 15.8, -rz), Color3.fromRGB(40, 48, 68), Enum.Material.Metal, false)
		makePart(sectorModel, `CeilingNeon_{idx}`, Vector3.new(18.0, 0.25, 0.8), sectorFrame * CFrame.new(2.0, 14.98, -rz), theme.AccentColor, Enum.Material.Neon, false)
		createPointLight(rib, Color3.fromRGB(220, 235, 255), 1.5, 50)
	end
	-- Sleek Sector roof canopy with central tinted skylight strip
	makePart(sectorModel, "SectorRoofLeft", Vector3.new(10.0, 0.8, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(-9.0, 16.5, -(SECTOR_LENGTH * 0.5 + 0.5)), Color3.fromRGB(34, 42, 60), Enum.Material.Metal, true)
	makePart(sectorModel, "SectorRoofRight", Vector3.new(8.0, 0.8, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(10.0, 16.5, -(SECTOR_LENGTH * 0.5 + 0.5)), Color3.fromRGB(34, 42, 60), Enum.Material.Metal, true)
	makePart(sectorModel, "SectorSkylight", Vector3.new(10.4, 0.35, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(1.0, 16.6, -(SECTOR_LENGTH * 0.5 + 0.5)), Color3.fromRGB(130, 200, 255), Enum.Material.Glass, true, 0.58, nil, false)
end

local function buildSectorEntryGate(
	sectorModel: Model,
	sector: SectorsConfig.SectorDef,
	theme: SectorTheme,
	heroFolder: Folder,
	sectorFrame: CFrame,
	outwardDir: Vector3
)
	local entryGate = cloneHeroAsset(heroFolder, "VaultDoor")
	entryGate.Name = "EntryGate"
	entryGate:SetAttribute("SectorId", sector.Id)

	local gatePos = (sectorFrame * CFrame.new(2.5, 0, -0.5)).Position
	local gateCFrame = CFrame.lookAt(gatePos, gatePos - outwardDir)
	entryGate:PivotTo(gateCFrame)

	local isFree = (sector.UnlockCost == 0 and sector.RequiredRebirths == 0)
	local doorCollider = entryGate:FindFirstChild("DoorCollider")
	if doorCollider and doorCollider:IsA("BasePart") then
		doorCollider.CanCollide = false
		doorCollider.CanQuery = false
		doorCollider.CanTouch = false
	end

	local doorPanel = entryGate:FindFirstChild("DoorPanel")
	local doorWheel = entryGate:FindFirstChild("DoorWheel")
	local statusLED = entryGate:FindFirstChild("StatusLED")

	if isFree then
		local hingeWorld = gateCFrame * CFrame.new(-3.75, 0, -1.10)
		local openTransform = hingeWorld * CFrame.Angles(0, math.rad(105), 0) * hingeWorld:Inverse()
		if doorPanel and doorPanel:IsA("BasePart") then
			doorPanel.CFrame = openTransform * doorPanel.CFrame
		end
		if doorWheel and doorWheel:IsA("BasePart") then
			doorWheel.CFrame = openTransform * doorWheel.CFrame
		end
	end
	if statusLED and statusLED:IsA("BasePart") then
		statusLED.Color = if isFree then Color3.fromRGB(65, 255, 130) else Color3.fromRGB(255, 85, 75)
	end

	local gateBarrier = makePart(
		entryGate,
		"GateBarrier",
		Vector3.new(7.5, 10.6, 1.4),
		gateCFrame * CFrame.new(0, 5.3, 0),
		theme.AccentColor,
		Enum.Material.ForceField,
		not isFree,
		if isFree then 1 else 0.72,
		nil,
		false
	)
	gateBarrier:SetAttribute("SectorId", sector.Id)

	if not isFree then
		local unlockPrompt = Instance.new("ProximityPrompt")
		unlockPrompt.Name = "UnlockPrompt"
		unlockPrompt.ActionText = "Desbloquear Setor"
		unlockPrompt.ObjectText = sector.DisplayName
		unlockPrompt.MaxActivationDistance = 10
		unlockPrompt.HoldDuration = 0
		unlockPrompt.RequiresLineOfSight = false
		unlockPrompt.Parent = gateBarrier
	end

	local signPos = (gateCFrame * CFrame.new(0, 15.8, -0.2)).Position
	local _, sBg = createSignBoard(entryGate, "SectorSign", Vector3.new(12.4, 3.4, 0.55), CFrame.lookAt(signPos, Vector3.new(0, signPos.Y, 0)), Enum.NormalId.Front, Vector2.new(620, 170), theme.AccentColor, 14)
	createTextLabel(sBg, "DisplayName", `SETOR {sector.Index}: {string.upper(sector.DisplayName)}`, UDim2.fromScale(0.04, 0.08), UDim2.fromScale(0.92, 0.45), Color3.fromRGB(255, 255, 255))
	local badgeText = if isFree
		then "GRÁTIS — ENTRE AGORA!"
		elseif sector.RequiredRebirths > 0 then `{formatCompactCash(sector.UnlockCost)} + {sector.RequiredRebirths} REBIRTH`
		else `DESBLOQUEAR: {formatCompactCash(sector.UnlockCost)}`
	createTextLabel(sBg, "PriceBadge", badgeText, UDim2.fromScale(0.06, 0.54), UDim2.fromScale(0.88, 0.38), theme.AccentColor)

	entryGate.Parent = sectorModel
end

local function buildSectorHazards(
	sectorModel: Model,
	sector: SectorsConfig.SectorDef,
	theme: SectorTheme,
	heroFolder: Folder,
	sectorFrame: CFrame
)
	local hazardFolder = Instance.new("Folder")
	hazardFolder.Name = "HazardFolder"
	hazardFolder.Parent = sectorModel

	local laserZPositions: { number } = { -28, -50, -78, -104 }
	local isMovingLaser = (sector.Index == 2 or sector.Index == 5)
	for i = 1, theme.LaserCount do
		local lz = laserZPositions[i]
		if lz then
			buildLaserHazard(hazardFolder, heroFolder, sectorFrame, i, lz, theme.AccentColor, isMovingLaser and (i % 2 == 0))
		end
	end

	if theme.HasCameras then
		for idx, spec in ipairs({ { x = 12.8, z = -22 }, { x = -5.0, z = -62 }, { x = 12.8, z = -100 } }) do
			local cam = cloneHeroAsset(heroFolder, "SecurityCamera")
			cam.Name = `SecurityCamera_{idx}`
			cam:SetAttribute("HazardType", "Camera")
			cam:SetAttribute("SweepAngle", 45)
			cam:SetAttribute("SweepSpeed", 1.1 + sector.Index * 0.15)
			local camPos = (sectorFrame * CFrame.new(spec.x, 10.6, spec.z)).Position
			local lookTgt = (sectorFrame * CFrame.new(3.5, 2.0, spec.z - 8.0)).Position
			cam:PivotTo(CFrame.lookAt(camPos, lookTgt))
			local em = cam:FindFirstChild("Emissive")
			if em and em:IsA("BasePart") then
				em.Color = Color3.fromRGB(255, 65, 75)
				local spot = Instance.new("SpotLight")
				spot.Color = Color3.fromRGB(255, 95, 95)
				spot.Brightness = 2.0
				spot.Range = 36
				spot.Angle = 55
				spot.Face = Enum.NormalId.Front
				spot.Parent = em
			end
			cam.Parent = hazardFolder
		end
	end

	if theme.HasBioPools then
		for idx, off in ipairs({ Vector2.new(1.5, -36), Vector2.new(7.5, -60), Vector2.new(1.0, -86), Vector2.new(7.5, -108) }) do
			local poolModel = Instance.new("Model")
			poolModel.Name = `BioPool_{idx}`
			poolModel:SetAttribute("HazardType", "BioToxic")
			makePart(poolModel, "PoolRim", Vector3.new(0.24, 9.6, 9.6), sectorFrame * CFrame.new(off.X, 0.12, off.Y) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(48, 58, 62), Enum.Material.Metal, false, 0, Enum.PartType.Cylinder)
			local poolCore = makePart(poolModel, "ToxicCore", Vector3.new(0.18, 8.2, 8.2), sectorFrame * CFrame.new(off.X, 0.16, off.Y) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(115, 255, 65), Enum.Material.Neon, false, 0, Enum.PartType.Cylinder)
			createPointLight(poolCore, Color3.fromRGB(120, 255, 70), 1.1, 18)
			poolModel.PrimaryPart = poolCore
			poolModel.Parent = hazardFolder
		end
	end

	if theme.TurretCount > 0 then
		local turretSpecs = { { x = 10.2, z = -44 }, { x = -2.2, z = -92 } }
		for i = 1, math.min(theme.TurretCount, #turretSpecs) do
			local spec = turretSpecs[i]
			makePart(hazardFolder, `TurretPlinth_{i}`, Vector3.new(1.2, 4.4, 4.4), sectorFrame * CFrame.new(spec.x, 0.6, spec.z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(52, 60, 78), Enum.Material.Metal, true, 0, Enum.PartType.Cylinder)
			local turret = cloneHeroAsset(heroFolder, "SentinelTurret")
			turret.Name = `SentinelTurret_{i}`
			turret:SetAttribute("HazardType", "Turret")
			turret:SetAttribute("TurretIndex", i)
			local tPos = (sectorFrame * CFrame.new(spec.x, 1.2, spec.z)).Position
			local tTarget = (sectorFrame * CFrame.new(3.5, 1.2, spec.z + 10.0)).Position
			turret:PivotTo(CFrame.lookAt(tPos, tTarget))
			turret.Parent = hazardFolder
		end
	end

	if theme.CycleDoorCount > 0 then
		local doorZ = { -64, -98 }
		for i = 1, math.min(theme.CycleDoorCount, #doorZ) do
			local zPos = doorZ[i]
			local doorModel = Instance.new("Model")
			doorModel.Name = `CycleDoor_{i}`
			doorModel:SetAttribute("HazardType", "CycleDoor")
			doorModel:SetAttribute("CyclePeriod", 5.0)
			makePart(doorModel, "LeafLeft", Vector3.new(3.2, 10.0, 1.4), sectorFrame * CFrame.new(-4.2, 5.0, zPos), theme.WallColor, Enum.Material.Metal, true)
			makePart(doorModel, "LeafRight", Vector3.new(3.2, 10.0, 1.4), sectorFrame * CFrame.new(12.2, 5.0, zPos), theme.WallColor, Enum.Material.Metal, true)
			makePart(doorModel, "CycleDoorHeader", Vector3.new(18.0, 2.6, 1.8), sectorFrame * CFrame.new(4.0, 11.3, zPos), theme.AccentColor, Enum.Material.SmoothPlastic, true)
			doorModel.Parent = hazardFolder
		end
	end

	if theme.HasCrystals then
		for idx, off in ipairs({ Vector2.new(-3.2, -20), Vector2.new(11.4, -116), Vector2.new(-3.2, -122) }) do
			local cluster = WorldBuilderKit.buildCrystalCluster((sectorFrame * CFrame.new(off.X, 0, off.Y)).Position, 0.85, theme.AccentColor, hazardFolder)
			cluster.Name = `CosmicCrystal_{idx}`
		end
	end
end

local function buildSecretVault(sectorModel: Model, sector: SectorsConfig.SectorDef, sectorFrame: CFrame)
	local vaultSpot = Instance.new("Model")
	vaultSpot.Name = "SecretVaultSpot"
	vaultSpot:SetAttribute("SectorId", sector.Id)

	makePart(vaultSpot, "AlcoveFloor", Vector3.new(6.8, 2.0, 14.4), sectorFrame * CFrame.new(17.2, -1.0, -81.0), Color3.fromRGB(48, 30, 42), Enum.Material.SmoothPlastic, true)
	makePart(vaultSpot, "AlcoveBackWall", Vector3.new(1.2, 11.0, 14.4), sectorFrame * CFrame.new(20.6, 5.5, -81.0), Color3.fromRGB(58, 34, 48), Enum.Material.Metal, true)
	for _, side in ipairs({ -1, 1 }) do
		makePart(vaultSpot, if side < 0 then "AlcoveSideFront" else "AlcoveSideBack", Vector3.new(7.4, 11.0, 1.2), sectorFrame * CFrame.new(17.2, 5.5, -81.0 + side * 6.8), Color3.fromRGB(58, 34, 48), Enum.Material.Metal, true)
	end
	makePart(vaultSpot, "AlcoveCeiling", Vector3.new(7.4, 1.2, 14.4), sectorFrame * CFrame.new(17.2, 10.6, -81.0), Color3.fromRGB(48, 30, 42), Enum.Material.Metal, true)

	local spawnMarker = makeVolume(vaultSpot, "SpawnMarker", Vector3.new(3, 1, 3), sectorFrame * CFrame.new(17.2, 0.5, -81.0))
	vaultSpot.PrimaryPart = spawnMarker

	local secretDoor, sdBg = createSignBoard(vaultSpot, "SecretDoor", Vector3.new(0.9, 10.0, 14.0), sectorFrame * CFrame.new(13.9, 5.0, -81.0), Enum.NormalId.Left, Vector2.new(700, 500), Color3.fromRGB(255, 65, 85), 14)
	secretDoor.CanCollide = true
	secretDoor.Color = Color3.fromRGB(70, 32, 46)
	secretDoor.Material = Enum.Material.Metal
	createTextLabel(sdBg, "SecretTitle", "COFRE SECRETO", UDim2.fromScale(0.1, 0.22), UDim2.fromScale(0.8, 0.26), Color3.fromRGB(255, 75, 95))
	createTextLabel(sdBg, "SecretSub", "ABRE NO APAGÃO VERMELHO", UDim2.fromScale(0.1, 0.54), UDim2.fromScale(0.8, 0.22), Color3.fromRGB(255, 220, 120))

	vaultSpot.Parent = sectorModel
end

local function buildSector(sector: SectorsConfig.SectorDef, heroFolder: Folder): Model
	local theme = SECTOR_THEMES[sector.Id]
	assert(theme ~= nil, `Missing theme for sector {sector.Id}`)

	local sectorModel = Instance.new("Model")
	sectorModel.Name = sector.Id
	sectorModel:SetAttribute("SectorId", sector.Id)
	sectorModel:SetAttribute("SectorIndex", sector.Index)

	local outwardDir = dirFromNorth(theme.AngleDeg)
	local sectorFrame = CFrame.lookAt(outwardDir * SECTOR_FRONT_RADIUS, outwardDir * (SECTOR_FRONT_RADIUS + 10))

	buildSectorShell(sectorModel, sectorFrame, theme)
	buildSectorEntryGate(sectorModel, sector, theme, heroFolder, sectorFrame, outwardDir)

	local entryPadDest = makeVolume(sectorModel, "EntryPadDestination", Vector3.new(5, 1, 5), sectorFrame * CFrame.new(2.5, 0.5, -10.0))
	entryPadDest:SetAttribute("SectorId", sector.Id)

	local zoneVol = makeVolume(sectorModel, "ZoneVolume", Vector3.new(28.0, 22.0, SECTOR_LENGTH - 2.0), sectorFrame * CFrame.new(0, 11.0, -(SECTOR_LENGTH * 0.5 + 1.0)))
	zoneVol:SetAttribute("SectorId", sector.Id)

	local returnVol = makeVolume(sectorModel, "ReturnCorridorZone", Vector3.new(7.4, 16.0, SECTOR_LENGTH - 4.0), sectorFrame * CFrame.new(-10.0, 8.0, -(SECTOR_LENGTH * 0.5 - 1.0)))
	returnVol:SetAttribute("SectorId", sector.Id)

	local spawnFolder = Instance.new("Folder")
	spawnFolder.Name = "SpawnPoints"
	spawnFolder.Parent = sectorModel
	for idx, off in ipairs({
		Vector2.new(2.5, -12.5),
		Vector2.new(-1.0, -34.0),
		Vector2.new(8.2, -55.0),
		Vector2.new(-0.5, -77.0),
		Vector2.new(8.5, -98.0),
		Vector2.new(3.0, -118.0),
	}) do
		local sp = makeVolume(spawnFolder, `Spawn_{idx}`, Vector3.new(4, 0.5, 4), sectorFrame * CFrame.new(off.X, 0.25, off.Y))
		sp:SetAttribute("SpawnIndex", idx)
		sp:SetAttribute("SectorId", sector.Id)
	end

	local wpFolder = Instance.new("Folder")
	wpFolder.Name = "PatrolWaypoints"
	wpFolder.Parent = sectorModel
	local wpOffsets: { Vector2 } = if sector.Index >= 3
		then { Vector2.new(-1.5, -24.0), Vector2.new(9.0, -40.0), Vector2.new(9.0, -82.0), Vector2.new(3.5, -112.0), Vector2.new(-2.0, -90.0), Vector2.new(-2.0, -52.0) }
		else { Vector2.new(-1.5, -28.0), Vector2.new(8.5, -56.0), Vector2.new(8.5, -96.0), Vector2.new(-1.5, -72.0) }
	for idx, off in ipairs(wpOffsets) do
		local wp = makeVolume(wpFolder, `WP_{idx}`, Vector3.new(2, 1, 2), sectorFrame * CFrame.new(off.X, 1.0, off.Y))
		wp:SetAttribute("WaypointIndex", idx)
	end

	buildSectorHazards(sectorModel, sector, theme, heroFolder, sectorFrame)
	if theme.HasSecretVault then
		buildSecretVault(sectorModel, sector, sectorFrame)
	end

	return sectorModel
end

function WorldBuilder.BuildFacility(): BuildSummary
	local heroFolder = ensureHeroAssets()

	local starterBaseplate = Workspace:FindFirstChild("Baseplate")
	if starterBaseplate then
		starterBaseplate:Destroy()
	end
	local starterSpawn = Workspace:FindFirstChild("SpawnLocation")
	if starterSpawn then
		starterSpawn:Destroy()
	end
	local oldFacility = Workspace:FindFirstChild("Facility")
	if oldFacility then
		oldFacility:Destroy()
	end

	local facility = Instance.new("Folder")
	facility.Name = "Facility"
	facility.Parent = Workspace

	buildSubDeck(facility)
	task.wait()

	local hub = buildHub()
	hub.Parent = facility
	task.wait()

	local pads = buildTeleportPads()
	pads.Parent = facility
	task.wait()

	local basesFolder = Instance.new("Folder")
	basesFolder.Name = "Bases"
	basesFolder.Parent = facility

	local totalCapsules = 0
	for baseIdx, angleDeg in ipairs(BASE_ANGLES_DEG) do
		local baseModel = buildBase(baseIdx, angleDeg, heroFolder)
		baseModel.Parent = basesFolder
		totalCapsules += 18
		task.wait()
	end

	local sectorsFolder = Instance.new("Folder")
	sectorsFolder.Name = "Sectors"
	sectorsFolder.Parent = facility

	local sectorCount = 0
	for _, sector in ipairs(SectorsConfig.List) do
		local sectorModel = buildSector(sector, heroFolder)
		sectorModel.Parent = sectorsFolder
		sectorCount += 1
		task.wait()
	end

	applyFacilityLighting()

	return {
		BaseCount = #BASE_ANGLES_DEG,
		SectorCount = sectorCount,
		TeleportPadCount = #SectorsConfig.List,
		CapsuleCount = totalCapsules,
	}
end

function WorldBuilder.EnsureFacilityBuilt(): Folder
	local existing = Workspace:FindFirstChild("Facility")
	if existing and existing:IsA("Folder") and existing:FindFirstChild("Hub") and existing:FindFirstChild("Sectors") then
		applyFacilityLighting()
		return existing
	end
	WorldBuilder.BuildFacility()
	local created = Workspace:FindFirstChild("Facility")
	assert(created ~= nil and created:IsA("Folder"), "Facility build failed")
	return created
end

return WorldBuilder
