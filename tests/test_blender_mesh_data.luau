--!strict
-- Validates AnomaliesKitData, HeroAssetsData, Base64 decoding, sockets, helper parts,
-- and exact triangle budgets under Lune.
-- Run: lune run tests/test_blender_mesh_data.luau

local process = require("@lune/process")
local AnomaliesConfig = require("../src/shared/Config/AnomaliesConfig")
local AnomaliesKitData = require("../src/shared/BlenderMeshData/AnomaliesKitData")
local HeroAssetsData = require("../src/shared/BlenderMeshData/HeroAssetsData")

local passed, failed = 0, 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}\n      {err}`)
	end
end

local B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_DECODE: { [number]: number } = table.create(256, -1)
for i = 1, #B64_ALPHABET do
	B64_DECODE[string.byte(B64_ALPHABET, i)] = i - 1
end

local function decodeBase64(encoded: string): buffer
	local len = #encoded
	local padding = 0
	if string.sub(encoded, len, len) == "=" then
		padding += 1
	end
	if len >= 2 and string.sub(encoded, len - 1, len - 1) == "=" then
		padding += 1
	end
	local outLen = (len // 4) * 3 - padding
	local buf = buffer.create(outLen)
	local outIdx = 0
	for i = 1, len, 4 do
		local c1 = B64_DECODE[string.byte(encoded, i)]
		local c2 = B64_DECODE[string.byte(encoded, i + 1)]
		local b3 = string.byte(encoded, i + 2)
		local b4 = string.byte(encoded, i + 3)
		local c3 = if b3 == 61 then 0 else B64_DECODE[b3]
		local c4 = if b4 == 61 then 0 else B64_DECODE[b4]
		local combined = bit32.bor(bit32.lshift(c1, 18), bit32.lshift(c2, 12), bit32.lshift(c3, 6), c4)
		if outIdx < outLen then
			buffer.writeu8(buf, outIdx, bit32.band(bit32.rshift(combined, 16), 0xFF))
			outIdx += 1
		end
		if outIdx < outLen and b3 ~= 61 then
			buffer.writeu8(buf, outIdx, bit32.band(bit32.rshift(combined, 8), 0xFF))
			outIdx += 1
		end
		if outIdx < outLen and b4 ~= 61 then
			buffer.writeu8(buf, outIdx, bit32.band(combined, 0xFF))
			outIdx += 1
		end
	end
	return buf
end

local function countAndValidateModel(spec: any, minTris: number, maxTris: number): number
	assert(type(spec.Name) == "string" and #spec.Name > 0, "Name required")
	assert(type(spec.Parts) == "table" and #spec.Parts >= 1, `{spec.Name} must have Parts`)
	local totalTris = 0
	for _, part in spec.Parts do
		local vBuf = decodeBase64(part.Vertices)
		local tBuf = decodeBase64(part.Triangles)
		local vCount = buffer.len(vBuf) // 2
		local tCount = buffer.len(tBuf) // 2
		assert(vCount >= 9 and vCount % 3 == 0, `{spec.Name}.{part.Name} valid vertex float count`)
		assert(tCount >= 3 and tCount % 3 == 0, `{spec.Name}.{part.Name} valid tri index count`)
		local numVerts = vCount // 3
		for i = 0, vCount - 1 do
			local f = buffer.readi16(vBuf, i * 2) / 1000
			assert(f == f and math.abs(f) < 32, `{spec.Name}.{part.Name} finite vertex coord`)
		end
		for i = 0, tCount - 1 do
			local idx = buffer.readu16(tBuf, i * 2)
			assert(idx >= 1 and idx <= numVerts, `{spec.Name}.{part.Name} tri idx {idx} in 1..{numVerts}`)
		end
		totalTris += tCount // 3
	end
	assert(totalTris >= minTris and totalTris <= maxTris, `{spec.Name} tris={totalTris} outside [{minTris}, {maxTris}]`)
	return totalTris
end

test("AnomaliesKitData matches all 7 BaseMeshKeys with 4 required Sockets", function()
	local byName: { [string]: any } = {}
	for _, spec in AnomaliesKitData do
		byName[spec.Name] = spec
	end
	for _, baseKey in AnomaliesConfig.BaseMeshKeys do
		local spec = byName[baseKey]
		assert(spec ~= nil, `missing BaseMeshKey {baseKey}`)
		assert(spec.Category == "AnomaliesKit/Bases", `{baseKey} category`)
		countAndValidateModel(spec, 120, 1200)
		local hasSocket: { [string]: boolean } = {}
		for _, att in spec.Attachments or {} do
			hasSocket[att.Name] = true
		end
		for _, req in { "SocketTop", "SocketFront", "SocketOrbit", "SocketAura" } do
			assert(hasSocket[req], `{baseKey} missing {req}`)
		end
	end
end)

test("AnomaliesKitData matches all 8 AccessoryKeys with MountPoint and TargetSocket", function()
	local expectedTarget: { [string]: string } = {
		GlowingEyes = "SocketFront",
		CrystalSpikes = "SocketTop",
		OrbitalRings = "SocketOrbit",
		MiniCrown = "SocketTop",
		CyberAntenna = "SocketTop",
		VoidTentacles = "SocketOrbit",
		HazardHalo = "SocketAura",
		RubberDuckCrest = "SocketTop",
	}
	local byName: { [string]: any } = {}
	for _, spec in AnomaliesKitData do
		byName[spec.Name] = spec
	end
	for _, accKey in AnomaliesConfig.AccessoryKeys do
		local spec = byName[accKey]
		assert(spec ~= nil, `missing AccessoryKey {accKey}`)
		assert(spec.Category == "AnomaliesKit/Accessories", `{accKey} category`)
		countAndValidateModel(spec, 60, 600)
		assert(spec.Attributes ~= nil and spec.Attributes.TargetSocket == expectedTarget[accKey], `{accKey} TargetSocket`)
		local hasMount = false
		for _, att in spec.Attachments or {} do
			if att.Name == "MountPoint" then
				hasMount = true
			end
		end
		assert(hasMount, `{accKey} missing MountPoint`)
	end
end)

test("HeroAssetsData contains all 8 Hero models with required named parts and budgets", function()
	local byName: { [string]: any } = {}
	for _, spec in HeroAssetsData do
		byName[spec.Name] = spec
	end
	local expectedHero = {
		"ContainmentCapsule",
		"VaultDoor",
		"LaserEmitter",
		"SecurityCamera",
		"SentinelTurret",
		"GuardianPatrol",
		"GuardianStalker",
		"ContainmentBackpack",
	}
	for _, heroName in expectedHero do
		local spec = byName[heroName]
		assert(spec ~= nil, `missing Hero {heroName}`)
		assert(spec.Category == "Hero", `{heroName} category`)
		local isGuardian = string.sub(heroName, 1, 8) == "Guardian"
		countAndValidateModel(spec, if isGuardian then 400 else 250, if isGuardian then 3500 else 2500)
	end

	local cap = byName.ContainmentCapsule
	local capParts: { [string]: any } = {}
	for _, p in cap.Parts do capParts[p.Name] = p end
	for _, hp in cap.HelperParts or {} do capParts[hp.Name] = hp end
	assert(capParts.AnchorPart ~= nil, "ContainmentCapsule.AnchorPart")
	assert(capParts.StatusRing ~= nil and capParts.StatusRing.Material == "Neon", "ContainmentCapsule.StatusRing Neon")
	assert(capParts.GlassDome ~= nil and capParts.GlassDome.Material == "Glass" and math.abs(capParts.GlassDome.Transparency - 0.72) < 0.01, "ContainmentCapsule.GlassDome")

	local vd = byName.VaultDoor
	local vdParts: { [string]: any } = {}
	for _, p in vd.Parts do vdParts[p.Name] = p end
	assert(vdParts.DoorWheel ~= nil, "VaultDoor.DoorWheel")
	assert(vdParts.StatusLED ~= nil and vdParts.StatusLED.Material == "Neon", "VaultDoor.StatusLED Neon")

	for _, gName in { "GuardianPatrol", "GuardianStalker" } do
		local g = byName[gName]
		local gp: { [string]: any } = {}
		for _, p in g.Parts do gp[p.Name] = p end
		assert(gp.Body ~= nil and gp.Head ~= nil and gp.GlowCore ~= nil, `{gName} Body/Head/GlowCore`)
	end
end)

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
