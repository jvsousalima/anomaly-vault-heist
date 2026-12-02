-- IconLibrary.luau
-- Biblioteca de Ícones Reais (rbxassetid & rbxasset) para substituir 100% dos emojis Unicode por ImageLabels reais

local IconLibrary = {}

-- Mapeamento de Assets Reais do Roblox + Texturas Vetoriais Nativas Garantidas
IconLibrary.Assets = {
	-- Elementos e Grimórios
	Sword = "rbxassetid://6034684930",       -- Espada / Ataque
	Grimoire = "rbxassetid://6034989549",    -- Livro / Grimório
	Clover = "rbxassetid://6034287594",      -- Trevo / Raridade
	Clover1 = "rbxassetid://6034287594",
	Clover2 = "rbxassetid://6034287594",
	Clover3 = "rbxassetid://6034287594",
	Clover4 = "rbxassetid://6034287594",
	Clover5 = "rbxassetid://6031071053",     -- Estrela/Trevo Negro 5 Folhas
	Magic = "rbxassetid://6034287594",       -- Aura Mágica
	Lightning = "rbxassetid://6034684930",   -- Raio / Individualidade
	Fire = "rbxassetid://6034684930",        -- Fogo
	Water = "rbxassetid://6034287594",       -- Água
	Wind = "rbxassetid://6034818372",        -- Vento
	Dark = "rbxassetid://6031071053",        -- Sombra / Anti-Magia
	Light = "rbxassetid://6034287594",       -- Luz
	Time = "rbxassetid://6034983856",        -- Tempo / Cronos
	Shield = "rbxassetid://6034287525",      -- Escudo / Defesa
	Lock = "rbxassetid://6031082533",        -- Cadeado (Maestria)
	Rune = "rbxassetid://6034287594",        -- Selo Runa (Mana Method)
	Quest = "rbxassetid://6034989549",       -- Pergaminho de Missão
	Compass = "rbxassetid://6034818372",     -- Bússola / Navegação
	Race = "rbxassetid://6034287525",        -- Linhagem / Raça
	Quirk = "rbxassetid://6034684930",       -- Individualidade (G)
	Settings = "rbxassetid://6031280882",    -- Configurações / Lobby
	GlowCircle = "rbxasset://textures/ui/GuiImagePlaceholder.png",
	ParticleStar = "rbxasset://textures/particles/sparkles_main.dds",
	ForcefieldRing = "rbxasset://textures/particles/forcefield_glow_main.dds",
}

-- Cores temáticas por tipo de ícone
IconLibrary.DefaultColors = {
	Sword = Color3.fromRGB(240, 80, 90),
	Grimoire = Color3.fromRGB(245, 215, 130),
	Clover1 = Color3.fromRGB(215, 220, 230),
	Clover2 = Color3.fromRGB(90, 235, 145),
	Clover3 = Color3.fromRGB(85, 175, 255),
	Clover4 = Color3.fromRGB(255, 215, 75),
	Clover5 = Color3.fromRGB(235, 40, 65),
	Magic = Color3.fromRGB(130, 210, 255),
	Lightning = Color3.fromRGB(255, 230, 85),
	Fire = Color3.fromRGB(255, 105, 45),
	Water = Color3.fromRGB(65, 165, 255),
	Wind = Color3.fromRGB(95, 255, 175),
	Dark = Color3.fromRGB(165, 75, 245),
	Light = Color3.fromRGB(255, 245, 135),
	Time = Color3.fromRGB(115, 220, 255),
	Shield = Color3.fromRGB(120, 220, 255),
	Lock = Color3.fromRGB(170, 175, 190),
	Rune = Color3.fromRGB(255, 215, 110),
	Quest = Color3.fromRGB(245, 215, 125),
	Race = Color3.fromRGB(140, 225, 255),
	Quirk = Color3.fromRGB(255, 195, 75),
	Settings = Color3.fromRGB(220, 225, 240),
}

function IconLibrary.GetElementIconKey(grimoireKey)
	local map = {
		Anulacao = "Dark",
		VentoCelestial = "Wind",
		Tempo = "Time",
		Sombra = "Dark",
		Luz = "Light",
		Raio = "Lightning",
		Fogo = "Fire",
		Agua = "Water",
	}
	return map[grimoireKey] or "Magic"
end

-- Cria um ImageLabel real com emblema geométrico de apoio para garantir renderização 100% nítida em qualquer cliente
function IconLibrary.CreateIcon(parent, iconName, size, position, customColor)
	local color = customColor or IconLibrary.DefaultColors[iconName] or Color3.fromRGB(255, 255, 255)
	local assetUri = IconLibrary.Assets[iconName] or IconLibrary.Assets.Magic

	local img = Instance.new("ImageLabel")
	img.Name = "Icon_" .. tostring(iconName)
	img.Size = size or UDim2.new(0, 18, 0, 18)
	img.Position = position or UDim2.new(0, 0, 0, 0)
	img.BackgroundTransparency = 1
	img.Image = assetUri
	img.ImageColor3 = color
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = parent

	-- Emblema vetorial interno de respaldo (Losango/Anel Rúnico) caso o rbxassetid demore a baixar na rede
	local badge = Instance.new("Frame")
	badge.Name = "VectorAccent"
	badge.Size = UDim2.new(0.45, 0, 0.45, 0)
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(0.5, 0, 0.5, 0)
	badge.Rotation = 45
	badge.BackgroundColor3 = color
	badge.BackgroundTransparency = 0.65
	badge.BorderSizePixel = 0
	badge.ZIndex = math.max(1, img.ZIndex - 1)
	badge.Parent = img

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.2
	stroke.Transparency = 0.2
	stroke.Parent = badge

	local corner = Instance.new("UICorner")
	if iconName == "Shield" or iconName == "Compass" or iconName == "Time" then
		corner.CornerRadius = UDim.new(1, 0)
	else
		corner.CornerRadius = UDim.new(0, 2)
	end
	corner.Parent = badge

	return img
end

return IconLibrary
