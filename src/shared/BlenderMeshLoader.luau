--!strict
-- BlenderMeshLoader.luau
-- Builds Roblox MeshPart Models from BlenderMeshData specs via AssetService:CreateEditableMesh()
-- and idempotently populates ReplicatedStorage/Assets (Edit/Server) or a client-local
-- ClientBlenderAssets cache with runtime Client hydration for replicated EditableMesh models.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

export type PartMeshSpec = {
	Name: string,
	Material: string,
	Color: { number },
	Pivot: { number },
	Transparency: number?,
	CanCollide: boolean?,
	CollisionFidelity: string?,
	Vertices: string | { number },
	Triangles: string | { number },
}

export type AttachmentSpec = {
	Name: string,
	Position: { number },
	Rotation: { number }?,
}

export type HelperPartSpec = {
	Name: string,
	Size: { number },
	Position: { number },
	CanCollide: boolean,
}

export type AssetMeshSpec = {
	Name: string,
	Category: string,
	Attributes: { [string]: any }?,
	Attachments: { AttachmentSpec }?,
	HelperParts: { HelperPartSpec }?,
	Parts: { PartMeshSpec },
}

type PartTemplateMap = { [string]: MeshPart }

local HYDRATE_TAG = "BlenderHydratable"

local MATERIAL_MAP: { [string]: Enum.Material } = {
	SmoothPlastic = Enum.Material.SmoothPlastic,
	Metal = Enum.Material.Metal,
	Neon = Enum.Material.Neon,
	Glass = Enum.Material.Glass,
}

local COLLISION_MAP: { [string]: Enum.CollisionFidelity } = {
	Box = Enum.CollisionFidelity.Box,
	Hull = Enum.CollisionFidelity.Hull,
	Default = Enum.CollisionFidelity.Default,
	PreciseConvexDecomposition = Enum.CollisionFidelity.PreciseConvexDecomposition,
}

local B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_DECODE: { [number]: number } = table.create(256, -1)
for i = 1, #B64_ALPHABET do
	B64_DECODE[string.byte(B64_ALPHABET, i)] = i - 1
end

local function isClientRuntime(): boolean
	return RunService:IsClient() and RunService:IsRunning()
end

local function getTemplateKey(category: string, key: string): string
	return `{category}/{key}`
end

local function decodeBase64ToBuffer(encoded: string): buffer
	local len = #encoded
	if len == 0 then
		return buffer.create(0)
	end
	assert(len % 4 == 0, `Invalid Base64 length ({len}): expected multiple of 4`)

	local padding = 0
	if string.sub(encoded, len, len) == "=" then
		padding += 1
	end
	if len >= 2 and string.sub(encoded, len - 1, len - 1) == "=" then
		padding += 1
	end
	assert(padding == 0 or string.find(string.sub(encoded, 1, len - padding), "=", 1, true) == nil, "Invalid Base64 padding")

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
		assert(
			c1 ~= nil and c1 >= 0 and c2 ~= nil and c2 >= 0 and c3 ~= nil and c3 >= 0 and c4 ~= nil and c4 >= 0,
			`Invalid Base64 character near index {i}`
		)
		local combined = bit32.bor(
			bit32.lshift(c1, 18),
			bit32.lshift(c2, 12),
			bit32.lshift(c3, 6),
			c4
		)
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

local function decodeVertices(raw: string | { number }): { number }
	if type(raw) == "table" then
		return raw
	end
	local buf = decodeBase64ToBuffer(raw)
	local count = buffer.len(buf) // 2
	local out = table.create(count)
	for i = 0, count - 1 do
		out[i + 1] = buffer.readi16(buf, i * 2) / 1000
	end
	return out
end

local function decodeTriangles(raw: string | { number }): { number }
	if type(raw) == "table" then
		return raw
	end
	local buf = decodeBase64ToBuffer(raw)
	local count = buffer.len(buf) // 2
	local out = table.create(count)
	for i = 0, count - 1 do
		out[i + 1] = buffer.readu16(buf, i * 2)
	end
	return out
end

local function createMeshPartFromGeometry(
	vertices: { number },
	triangles: { number },
	collisionFidelity: Enum.CollisionFidelity
): MeshPart
	local em = AssetService:CreateEditableMesh()
	assert(em ~= nil, "AssetService:CreateEditableMesh returned nil (EditableMesh memory budget exceeded)")
	local vertCount = #vertices // 3
	local vertIds = table.create(vertCount)
	local positions = table.create(vertCount)
	local normAccum = table.create(vertCount, Vector3.zero)

	for i = 1, vertCount do
		local base = (i - 1) * 3
		local pos = Vector3.new(vertices[base + 1], vertices[base + 2], vertices[base + 3])
		positions[i] = pos
		vertIds[i] = em:AddVertex(pos)
		normAccum[i] = Vector3.zero
	end

	local faceIds: { number } = {}
	local faceVertIndices: { { number } } = {}
	local triCount = #triangles // 3
	for t = 1, triCount do
		local base = (t - 1) * 3
		local i1 = triangles[base + 1]
		local i2 = triangles[base + 2]
		local i3 = triangles[base + 3]
		local p1, p2, p3 = positions[i1], positions[i2], positions[i3]
		local fn = (p2 - p1):Cross(p3 - p1)
		if fn.Magnitude > 1e-8 then
			local fid = em:AddTriangle(vertIds[i1], vertIds[i2], vertIds[i3])
			table.insert(faceIds, fid)
			table.insert(faceVertIndices, { i1, i2, i3 })
			normAccum[i1] += fn
			normAccum[i2] += fn
			normAccum[i3] += fn
		end
	end

	local normalIds = table.create(vertCount)
	for i = 1, vertCount do
		local n = normAccum[i]
		local unit = if n.Magnitude > 1e-6 then n.Unit else Vector3.yAxis
		normalIds[i] = em:AddNormal(unit)
	end

	for idx, fid in faceIds do
		local fvi = faceVertIndices[idx]
		em:SetFaceNormals(fid, { normalIds[fvi[1]], normalIds[fvi[2]], normalIds[fvi[3]] })
	end

	-- Freeze into a memory-light FixedSize EditableMesh and destroy the heavy unbounded allocation
	-- immediately so Client runtime stays well within Roblox's EditableMesh memory budget.
	local activeEm: EditableMesh = em
	local okFixed, fixedEm = pcall(function(): EditableMesh
		return AssetService:CreateEditableMeshAsync(Content.fromObject(em), {
			FixedSize = true,
		})
	end)
	if okFixed and fixedEm ~= nil then
		em:Destroy()
		activeEm = fixedEm
	end

	local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(activeEm), {
		CollisionFidelity = collisionFidelity,
		RenderFidelity = Enum.RenderFidelity.Precise,
	})
	-- Keep `activeEm` alive: Content.fromObject(activeEm) binds MeshPart rendering to it.
	return meshPart
end

local function ensureFolderPath(root: Instance, pathSegments: { string }): Folder
	local current: Instance = root
	for _, seg in pathSegments do
		local child = current:FindFirstChild(seg)
		if child ~= nil and child:IsA("Folder") then
			current = child
		else
			if child ~= nil then
				child:Destroy()
			end
			local folder = Instance.new("Folder")
			folder.Name = seg
			folder.Parent = current
			current = folder
		end
	end
	return current :: Folder
end

local function meshPartNeedsHydration(meshPart: MeshPart): boolean
	if meshPart.MeshContent.SourceType == Enum.ContentSourceType.None or meshPart.Size.Magnitude <= 0.01 then
		return true
	end
	if meshPart.MeshContent.SourceType == Enum.ContentSourceType.Object then
		local emObj = meshPart.MeshContent.Object
		if emObj == nil or not emObj:IsA("EditableMesh") then
			return true
		end
		local okVerts, verts = pcall(function()
			return (emObj :: EditableMesh):GetVertices()
		end)
		if not okVerts or verts == nil or #(verts :: { number }) == 0 then
			return true
		end
	end
	return false
end

local function isModelComplete(existing: Instance?, spec: AssetMeshSpec): boolean
	if existing == nil or not existing:IsA("Model") then
		return false
	end
	local root = existing.PrimaryPart
	if root == nil then
		return false
	end
	if not CollectionService:HasTag(existing, HYDRATE_TAG) then
		return false
	end
	if existing:GetAttribute("BlenderCategory") ~= spec.Category or existing:GetAttribute("BlenderKey") ~= spec.Name then
		return false
	end
	if spec.Attachments ~= nil then
		for _, attSpec in spec.Attachments do
			local att = root:FindFirstChild(attSpec.Name)
			if att == nil or not att:IsA("Attachment") then
				return false
			end
		end
	end
	if spec.Attributes ~= nil then
		for key, expectedVal in spec.Attributes do
			if existing:GetAttribute(key) ~= expectedVal then
				return false
			end
		end
	end
	for _, partSpec in spec.Parts do
		local child = existing:FindFirstChild(partSpec.Name)
		if child == nil or not child:IsA("MeshPart") then
			return false
		end
		if meshPartNeedsHydration(child) then
			return false
		end
	end
	if spec.HelperParts ~= nil then
		for _, hpSpec in spec.HelperParts do
			local child = existing:FindFirstChild(hpSpec.Name)
			if child == nil or not child:IsA("BasePart") then
				return false
			end
		end
	end
	return true
end

local BlenderMeshLoader = {}
local isEnsuring = false
local clientAssetsRoot: Folder? = nil
local clientTemplateCache: { [string]: PartTemplateMap } = {}
local watchedModels: { [Model]: RBXScriptConnection } = {}
local watchedAncestry: { [Instance]: RBXScriptConnection } = {}
local hydratorStarted = false
local hydratorConnection: RBXScriptConnection? = nil

local function indexTemplateFolder(assetsFolder: Folder)
	for _, desc in assetsFolder:GetDescendants() do
		if desc:IsA("Model") then
			local category = desc:GetAttribute("BlenderCategory")
			local key = desc:GetAttribute("BlenderKey")
			if type(category) == "string" and type(key) == "string" then
				local map: PartTemplateMap = {}
				for _, child in desc:GetChildren() do
					if child:IsA("MeshPart") then
						map[child.Name] = child
					end
				end
				clientTemplateCache[getTemplateKey(category, key)] = map
			end
		end
	end
end

local function hydrateMeshPart(meshPart: MeshPart, templatePart: MeshPart): boolean
	if not meshPartNeedsHydration(meshPart) then
		return false
	end

	local prevSize = meshPart.Size
	local prevCFrame = meshPart.CFrame
	local prevPivot = meshPart.PivotOffset

	local okApply = pcall(function()
		meshPart:ApplyMesh(templatePart)
	end)
	if okApply and not meshPartNeedsHydration(meshPart) then
		meshPart.Size = if prevSize.Magnitude > 0.01 then prevSize else templatePart.Size
		meshPart.PivotOffset = prevPivot
		meshPart.CFrame = prevCFrame
		return true
	end

	local replacement = templatePart:Clone()
	replacement.Name = meshPart.Name
	replacement.CFrame = prevCFrame
	replacement.PivotOffset = prevPivot
	replacement.Size = if prevSize.Magnitude > 0.01 then prevSize else templatePart.Size
	replacement.Color = meshPart.Color
	replacement.Material = meshPart.Material
	replacement.MaterialVariant = meshPart.MaterialVariant
	replacement.Transparency = meshPart.Transparency
	replacement.Reflectance = meshPart.Reflectance
	replacement.CastShadow = meshPart.CastShadow
	replacement.Anchored = meshPart.Anchored
	replacement.CanCollide = meshPart.CanCollide
	replacement.CanTouch = meshPart.CanTouch
	replacement.CanQuery = meshPart.CanQuery
	replacement.CollisionGroup = meshPart.CollisionGroup
	replacement.Massless = meshPart.Massless
	for attrName, attrVal in meshPart:GetAttributes() do
		replacement:SetAttribute(attrName, attrVal)
	end
	for _, child in meshPart:GetChildren() do
		child.Parent = replacement
	end
	local parentModel = meshPart.Parent
	replacement.Parent = parentModel
	if parentModel ~= nil and parentModel:IsA("Model") and parentModel.PrimaryPart == meshPart then
		parentModel.PrimaryPart = replacement
	end
	meshPart:Destroy()
	return true
end

function BlenderMeshLoader.BuildModelFromSpec(spec: AssetMeshSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.Name

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = model

	model.PrimaryPart = root
	model.WorldPivot = CFrame.new(0, 0, 0)

	if spec.Attachments ~= nil then
		for _, attSpec in spec.Attachments do
			local att = Instance.new("Attachment")
			att.Name = attSpec.Name
			att.Position = Vector3.new(attSpec.Position[1], attSpec.Position[2], attSpec.Position[3])
			if attSpec.Rotation ~= nil then
				att.Orientation = Vector3.new(attSpec.Rotation[1], attSpec.Rotation[2], attSpec.Rotation[3])
			end
			att.Parent = root
		end
	end

	if spec.HelperParts ~= nil then
		for _, hpSpec in spec.HelperParts do
			local hp = Instance.new("Part")
			hp.Name = hpSpec.Name
			hp.Size = Vector3.new(hpSpec.Size[1], hpSpec.Size[2], hpSpec.Size[3])
			hp.CFrame = CFrame.new(hpSpec.Position[1], hpSpec.Position[2], hpSpec.Position[3])
			hp.Transparency = 1
			hp.Anchored = true
			hp.CanCollide = hpSpec.CanCollide
			hp.CanTouch = false
			hp.CanQuery = hpSpec.CanCollide
			hp.CastShadow = false
			hp.TopSurface = Enum.SurfaceType.Smooth
			hp.BottomSurface = Enum.SurfaceType.Smooth
			hp.Parent = model
		end
	end

	model:SetAttribute("BlenderCategory", spec.Category)
	model:SetAttribute("BlenderKey", spec.Name)
	if spec.Attributes ~= nil then
		for key, value in spec.Attributes do
			model:SetAttribute(key, value)
		end
	end

	for _, partSpec in spec.Parts do
		local vertices = decodeVertices(partSpec.Vertices)
		local triangles = decodeTriangles(partSpec.Triangles)
		local colFid = COLLISION_MAP[partSpec.CollisionFidelity or "Box"] or Enum.CollisionFidelity.Box
		local meshPart = createMeshPartFromGeometry(vertices, triangles, colFid)
		meshPart.Name = partSpec.Name
		meshPart.Anchored = true
		meshPart.CanCollide = if partSpec.CanCollide ~= nil then partSpec.CanCollide else false
		meshPart.Material = MATERIAL_MAP[partSpec.Material] or Enum.Material.SmoothPlastic
		meshPart.Color = Color3.fromRGB(partSpec.Color[1], partSpec.Color[2], partSpec.Color[3])
		meshPart.Transparency = partSpec.Transparency or 0
		meshPart.Reflectance = if partSpec.Material == "Glass" then 0.12 else 0
		meshPart.CastShadow = if partSpec.Material == "Glass" then false else true
		meshPart.CFrame = CFrame.new(partSpec.Pivot[1], partSpec.Pivot[2], partSpec.Pivot[3])
		meshPart.Parent = model
	end

	CollectionService:AddTag(model, HYDRATE_TAG)
	return model
end

function BlenderMeshLoader.EnsureAssetsLoaded(): Folder
	while isEnsuring do
		task.wait()
	end
	isEnsuring = true

	local ok, result = pcall(function(): Folder
		local assetsFolder: Folder
		if isClientRuntime() then
			-- Client runtime uses an isolated local folder to avoid mutating or racing with ReplicatedStorage/Assets.
			if clientAssetsRoot == nil then
				local localRoot = Instance.new("Folder")
				localRoot.Name = "ClientBlenderAssets"
				clientAssetsRoot = localRoot
			end
			assetsFolder = clientAssetsRoot :: Folder
		else
			assetsFolder = ensureFolderPath(ReplicatedStorage, { "Assets" })
		end

		local sharedFolder = script.Parent
		assert(sharedFolder ~= nil, "BlenderMeshLoader must reside under ReplicatedStorage/Shared")
		local dataFolder = sharedFolder:WaitForChild("BlenderMeshData", 10)
		assert(dataFolder ~= nil, "Missing BlenderMeshData folder")

		local kitData = require(dataFolder:WaitForChild("AnomaliesKitData", 10) :: ModuleScript) :: { AssetMeshSpec }
		local heroData = require(dataFolder:WaitForChild("HeroAssetsData", 10) :: ModuleScript) :: { AssetMeshSpec }

		local allSpecs: { AssetMeshSpec } = {}
		for _, sp in kitData do
			table.insert(allSpecs, sp)
		end
		for _, sp in heroData do
			table.insert(allSpecs, sp)
		end

		for _, spec in allSpecs do
			local segments = string.split(spec.Category, "/")
			local targetFolder = ensureFolderPath(assetsFolder, segments)
			local existing = targetFolder:FindFirstChild(spec.Name)
			if not isModelComplete(existing, spec) then
				if existing ~= nil then
					existing:Destroy()
				end
				local model = BlenderMeshLoader.BuildModelFromSpec(spec)
				model.Parent = targetFolder
				task.wait()
			end
		end

		indexTemplateFolder(assetsFolder)
		return assetsFolder
	end)

	isEnsuring = false
	if not ok then
		error(`BlenderMeshLoader.EnsureAssetsLoaded failed: {result}`, 2)
	end
	return result
end

function BlenderMeshLoader.HydrateModel(model: Model): boolean
	if not model:IsA("Model") then
		return false
	end
	if clientAssetsRoot ~= nil and model:IsDescendantOf(clientAssetsRoot) then
		return false
	end
	local rsAssets = ReplicatedStorage:FindFirstChild("Assets")
	if rsAssets ~= nil and model:IsDescendantOf(rsAssets) then
		return false
	end

	local category = model:GetAttribute("BlenderCategory")
	local key = model:GetAttribute("BlenderKey")
	if type(category) ~= "string" or type(key) ~= "string" then
		return false
	end

	local cacheKey = getTemplateKey(category, key)
	local templateParts = clientTemplateCache[cacheKey]
	if templateParts == nil then
		BlenderMeshLoader.EnsureAssetsLoaded()
		templateParts = clientTemplateCache[cacheKey]
	end
	if templateParts == nil then
		return false
	end

	local hydratedAny = false
	for _, child in model:GetChildren() do
		if child:IsA("MeshPart") then
			local tmpl = templateParts[child.Name]
			if tmpl ~= nil and hydrateMeshPart(child, tmpl) then
				hydratedAny = true
			end
		end
	end

	if watchedModels[model] == nil then
		local childConn = model.ChildAdded:Connect(function(child)
			if child:IsA("MeshPart") then
				local tmpl = templateParts[child.Name]
				if tmpl ~= nil then
					hydrateMeshPart(child, tmpl)
				end
			end
		end)
		watchedModels[model] = childConn
		model.Destroying:Once(function()
			local conn = watchedModels[model]
			if conn ~= nil then
				conn:Disconnect()
				watchedModels[model] = nil
			end
		end)
	end

	return hydratedAny
end

local function trackHydratableInstance(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	if clientAssetsRoot ~= nil and inst:IsDescendantOf(clientAssetsRoot) then
		return
	end
	if inst:IsDescendantOf(Workspace) then
		task.spawn(BlenderMeshLoader.HydrateModel, inst)
		return
	end
	if watchedAncestry[inst] ~= nil then
		return
	end
	local conn = inst.AncestryChanged:Connect(function()
		if inst:IsDescendantOf(Workspace) then
			local activeConn = watchedAncestry[inst]
			if activeConn ~= nil then
				activeConn:Disconnect()
				watchedAncestry[inst] = nil
			end
			task.spawn(BlenderMeshLoader.HydrateModel, inst)
		end
	end)
	watchedAncestry[inst] = conn
	inst.Destroying:Once(function()
		local activeConn = watchedAncestry[inst]
		if activeConn ~= nil then
			activeConn:Disconnect()
			watchedAncestry[inst] = nil
		end
	end)
end

function BlenderMeshLoader.StartClientHydrator(): ()
	if not isClientRuntime() then
		return
	end
	if hydratorStarted then
		return
	end
	hydratorStarted = true

	BlenderMeshLoader.EnsureAssetsLoaded()

	for _, inst in CollectionService:GetTagged(HYDRATE_TAG) do
		trackHydratableInstance(inst)
	end
	hydratorConnection = CollectionService:GetInstanceAddedSignal(HYDRATE_TAG):Connect(trackHydratableInstance)
end

return BlenderMeshLoader
