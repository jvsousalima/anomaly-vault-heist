--!strict
-- WorldBuilderKit.luau
-- Biblioteca de construção procedural de mapas, arquitetura modular, curvas de Bézier e distribuição espacial (Poisson Disc).

export type PartSpec = {
	Name: string?,
	Size: Vector3?,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Anchored: boolean?,
	CastShadow: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance?,
}

local WorldBuilderKit = {}

function WorldBuilderKit.getOrCreateFolder(name: string, parent: Instance?): Folder
	local targetParent = parent or workspace
	local existing = targetParent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = targetParent
	return folder
end

function WorldBuilderKit.createPart(spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.Name or "Part"
	part.Size = spec.Size or Vector3.new(4, 1, 4)
	part.Anchored = if spec.Anchored ~= nil then spec.Anchored else true
	part.CanCollide = if spec.CanCollide ~= nil then spec.CanCollide else true
	part.CastShadow = if spec.CastShadow ~= nil then spec.CastShadow else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = spec.Material or Enum.Material.SmoothPlastic
	part.Color = spec.Color or Color3.fromRGB(200, 200, 200)
	part.Transparency = spec.Transparency or 0

	if spec.Shape then
		part.Shape = spec.Shape
	end
	if spec.CFrame then
		part.CFrame = spec.CFrame
	elseif spec.Position then
		part.Position = spec.Position
	end
	if spec.Parent then
		part.Parent = spec.Parent
	end
	return part
end

-- Distribuição natural sem sobreposição (Poisson-Disc simplificado com raio de exclusão central opcional)
function WorldBuilderKit.scatterPositions(
	center: Vector3,
	areaSize: Vector2,
	minDistance: number,
	maxCount: number,
	centerExclusionRadius: number?,
	seed: number?
): { Vector3 }
	local rng = Random.new(seed or os.clock() * 1000)
	local points: { Vector3 } = {}
	local minDistSq = minDistance * minDistance
	local exclSq = if centerExclusionRadius then centerExclusionRadius * centerExclusionRadius else 0
	local halfX = areaSize.X * 0.5
	local halfZ = areaSize.Y * 0.5

	local maxAttempts = maxCount * 25
	local attempts = 0

	while #points < maxCount and attempts < maxAttempts do
		attempts += 1
		local rx = rng:NextNumber(-halfX, halfX)
		local rz = rng:NextNumber(-halfZ, halfZ)
		local distFromCenterSq = rx * rx + rz * rz

		if distFromCenterSq >= exclSq then
			local candidate = Vector3.new(center.X + rx, center.Y, center.Z + rz)
			local valid = true
			for _, existing in ipairs(points) do
				local dx = candidate.X - existing.X
				local dz = candidate.Z - existing.Z
				if (dx * dx + dz * dz) < minDistSq then
					valid = false
					break
				end
			end
			if valid then
				table.insert(points, candidate)
			end
		end
	end

	return points
end

-- Avalia um ponto em uma curva de Bézier cúbica (0 <= t <= 1)
function WorldBuilderKit.evalCubicBezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local u = 1 - t
	local tt = t * t
	local uu = u * u
	local uuu = uu * u
	local ttt = tt * t
	return (uuu * p0) + (3 * uu * t * p1) + (3 * u * tt * p2) + (ttt * p3)
end

-- Constrói uma estrada/ponte contínua seguindo uma curva de Bézier cúbica
function WorldBuilderKit.buildBezierPath(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	segments: number,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?,
	parent: Instance?
): Model
	local model = Instance.new("Model")
	model.Name = "BezierPath"

	local count = math.max(2, segments)
	for i = 0, count - 1 do
		local t0 = i / count
		local t1 = (i + 1) / count
		local a = WorldBuilderKit.evalCubicBezier(p0, p1, p2, p3, t0)
		local b = WorldBuilderKit.evalCubicBezier(p0, p1, p2, p3, t1)
		local mid = (a + b) * 0.5
		local dist = (b - a).Magnitude

		WorldBuilderKit.createPart({
			Name = string.format("PathSegment_%d", i + 1),
			Size = Vector3.new(width, thickness, dist + 0.35),
			CFrame = CFrame.lookAt(mid, b),
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	if parent then
		model.Parent = parent
	end
	return model
end

-- Constrói uma cerca/guarda-corpo modular entre dois pontos
function WorldBuilderKit.buildFence(
	startPos: Vector3,
	endPos: Vector3,
	height: number,
	postSpacing: number,
	color: Color3,
	material: Enum.Material?,
	parent: Instance?
): Model
	local model = Instance.new("Model")
	model.Name = "ModularFence"
	local mat = material or Enum.Material.WoodPlanks

	local delta = endPos - startPos
	local totalLen = delta.Magnitude
	local dir = if totalLen > 0.001 then delta.Unit else Vector3.new(0, 0, 1)
	local numPosts = math.max(2, math.floor(totalLen / math.max(2, postSpacing)) + 1)

	for i = 0, numPosts - 1 do
		local alpha = i / (numPosts - 1)
		local pos = startPos:Lerp(endPos, alpha) + Vector3.new(0, height * 0.5, 0)
		WorldBuilderKit.createPart({
			Name = "FencePost",
			Size = Vector3.new(1, height, 1),
			CFrame = CFrame.lookAt(pos, pos + dir),
			Color = color,
			Material = mat,
			Parent = model,
		})
	end

	local mid = (startPos + endPos) * 0.5
	for _, railHeightFactor in ipairs({ 0.35, 0.78 }) do
		local railPos = mid + Vector3.new(0, height * railHeightFactor, 0)
		WorldBuilderKit.createPart({
			Name = "FenceRail",
			Size = Vector3.new(0.4, 0.5, totalLen),
			CFrame = CFrame.lookAt(railPos, railPos + dir),
			Color = color,
			Material = mat,
			Parent = model,
		})
	end

	if parent then
		model.Parent = parent
	end
	return model
end

-- Constrói um arco/portal arquitetônico modular
function WorldBuilderKit.buildArch(
	baseCFrame: CFrame,
	width: number,
	height: number,
	thickness: number,
	color: Color3,
	accentColor: Color3?,
	material: Enum.Material?,
	parent: Instance?
): Model
	local model = Instance.new("Model")
	model.Name = "ModularArch"
	local mat = material or Enum.Material.SmoothPlastic
	local acc = accentColor or Color3.fromRGB(255, 210, 60)

	local halfW = width * 0.5
	for _, side in ipairs({ -1, 1 }) do
		-- Base do pilar
		WorldBuilderKit.createPart({
			Name = "PillarBase",
			Size = Vector3.new(thickness * 1.4, 1.5, thickness * 1.4),
			CFrame = baseCFrame * CFrame.new(side * halfW, 0.75, 0),
			Color = acc,
			Material = mat,
			Parent = model,
		})
		-- Coluna
		WorldBuilderKit.createPart({
			Name = "PillarColumn",
			Size = Vector3.new(thickness, height, thickness),
			CFrame = baseCFrame * CFrame.new(side * halfW, height * 0.5, 0),
			Color = color,
			Material = mat,
			Parent = model,
		})
	end

	-- Viga superior
	WorldBuilderKit.createPart({
		Name = "TopBeam",
		Size = Vector3.new(width + thickness * 2.2, thickness * 1.3, thickness * 1.3),
		CFrame = baseCFrame * CFrame.new(0, height + thickness * 0.5, 0),
		Color = color,
		Material = mat,
		Parent = model,
	})

	-- Detalhe central iluminado
	WorldBuilderKit.createPart({
		Name = "ArchCrest",
		Size = Vector3.new(width * 0.6, thickness * 0.6, thickness * 1.45),
		CFrame = baseCFrame * CFrame.new(0, height + thickness * 0.5, 0),
		Color = acc,
		Material = Enum.Material.Neon,
		Parent = model,
	})

	if parent then
		model.Parent = parent
	end
	return model
end

-- Constrói árvores estilizadas ("Blocky", "Pine", "Spherical")
function WorldBuilderKit.buildProceduralTree(
	basePosition: Vector3,
	scale: number?,
	trunkColor: Color3?,
	leavesColor: Color3?,
	style: ("Blocky" | "Pine" | "Spherical")?,
	parent: Instance?
): Model
	local s = scale or 1
	local tColor = trunkColor or Color3.fromRGB(125, 82, 52)
	local lColor = leavesColor or Color3.fromRGB(72, 185, 85)
	local treeStyle = style or "Blocky"

	local model = Instance.new("Model")
	model.Name = "ProceduralTree_" .. treeStyle

	local trunkHeight = 7 * s
	local trunkWidth = 2.2 * s

	local trunk = WorldBuilderKit.createPart({
		Name = "Trunk",
		Size = Vector3.new(trunkWidth, trunkHeight, trunkWidth),
		Position = basePosition + Vector3.new(0, trunkHeight * 0.5, 0),
		Color = tColor,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	model.PrimaryPart = trunk

	if treeStyle == "Pine" then
		for tier = 1, 3 do
			local tierWidth = (9 - tier * 2) * s
			local tierHeight = 4.2 * s
			local yOffset = trunkHeight * 0.55 + (tier - 1) * (3.1 * s)
			WorldBuilderKit.createPart({
				Name = "PineLeaves_" .. tier,
				Size = Vector3.new(tierWidth, tierHeight, tierWidth),
				Position = basePosition + Vector3.new(0, yOffset, 0),
				Color = lColor,
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
		end
	elseif treeStyle == "Spherical" then
		WorldBuilderKit.createPart({
			Name = "CanopyMain",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(9 * s, 9 * s, 9 * s),
			Position = basePosition + Vector3.new(0, trunkHeight + 2.5 * s, 0),
			Color = lColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		WorldBuilderKit.createPart({
			Name = "CanopySide",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(6.5 * s, 6.5 * s, 6.5 * s),
			Position = basePosition + Vector3.new(2.8 * s, trunkHeight + 1.2 * s, 1.8 * s),
			Color = lColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	else
		-- Blocky / Tactile Toy
		WorldBuilderKit.createPart({
			Name = "CanopyMain",
			Size = Vector3.new(8.5 * s, 6.5 * s, 8.5 * s),
			Position = basePosition + Vector3.new(0, trunkHeight + 2.2 * s, 0),
			Color = lColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		WorldBuilderKit.createPart({
			Name = "CanopyTop",
			Size = Vector3.new(5.5 * s, 3.2 * s, 5.5 * s),
			Position = basePosition + Vector3.new(0, trunkHeight + 6.2 * s, 0),
			Color = lColor:Lerp(Color3.new(1, 1, 1), 0.12),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	if parent then
		model.Parent = parent
	end
	return model
end

-- Constrói um cluster de cristais iluminados (Neon)
function WorldBuilderKit.buildCrystalCluster(
	basePosition: Vector3,
	scale: number?,
	color: Color3?,
	parent: Instance?
): Model
	local s = scale or 1
	local cColor = color or Color3.fromRGB(0, 225, 255)
	local model = Instance.new("Model")
	model.Name = "CrystalCluster"

	local offsets = {
		{ pos = Vector3.new(0, 3.2 * s, 0), size = Vector3.new(1.8 * s, 6.5 * s, 1.8 * s), rot = CFrame.Angles(0.08, 0.4, -0.05) },
		{ pos = Vector3.new(1.4 * s, 2.0 * s, 0.8 * s), size = Vector3.new(1.3 * s, 4.2 * s, 1.3 * s), rot = CFrame.Angles(0.32, 1.1, 0.25) },
		{ pos = Vector3.new(-1.3 * s, 1.8 * s, -0.6 * s), size = Vector3.new(1.2 * s, 3.8 * s, 1.2 * s), rot = CFrame.Angles(-0.28, 2.2, -0.3) },
	}

	for idx, spec in ipairs(offsets) do
		local shard = WorldBuilderKit.createPart({
			Name = "CrystalShard_" .. idx,
			Size = spec.size,
			CFrame = CFrame.new(basePosition + spec.pos) * spec.rot,
			Color = cColor,
			Material = Enum.Material.Neon,
			Parent = model,
		})
		if idx == 1 then
			model.PrimaryPart = shard
			local light = Instance.new("PointLight")
			light.Color = cColor
			light.Brightness = 1.8
			light.Range = 14 * s
			light.Parent = shard
		end
	end

	if parent then
		model.Parent = parent
	end
	return model
end

-- Constrói um Pad circular interativo (Loja, Upgrade, Teleporte, Safezone) com letreiro flutuante
function WorldBuilderKit.buildInteractivePad(
	basePosition: Vector3,
	radius: number,
	mainColor: Color3,
	ringColor: Color3,
	labelText: string?,
	parent: Instance?
): Model
	local model = Instance.new("Model")
	model.Name = labelText or "InteractivePad"
	local diameter = radius * 2

	-- Anel externo
	local ring = WorldBuilderKit.createPart({
		Name = "PadRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.8, diameter + 1.4, diameter + 1.4),
		CFrame = CFrame.new(basePosition + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = ringColor,
		Material = Enum.Material.Neon,
		Parent = model,
	})

	-- Plataforma central
	local center = WorldBuilderKit.createPart({
		Name = "PadCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.0, diameter, diameter),
		CFrame = CFrame.new(basePosition + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = mainColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	model.PrimaryPart = center

	if labelText and labelText ~= "" then
		local bb = Instance.new("BillboardGui")
		bb.Name = "PadBillboard"
		bb.Size = UDim2.fromOffset(220, 60)
		bb.StudsOffset = Vector3.new(0, 4.5, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 85
		bb.Adornee = center
		bb.Parent = center

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = labelText
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextScaled = true
		lbl.Parent = bb

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(20, 20, 24)
		stroke.Thickness = 3
		stroke.Parent = lbl
	end

	local _ = ring
	if parent then
		model.Parent = parent
	end
	return model
end

return WorldBuilderKit
