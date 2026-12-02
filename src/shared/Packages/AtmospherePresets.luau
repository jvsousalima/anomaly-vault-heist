--!strict
-- AtmospherePresets.luau
-- Presets completos de Iluminação, Atmosfera e Pós-Processamento para mudar o visual do mapa em 1 linha.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

export type PresetName =
	"TactileToy"
	| "CyberpunkNeon"
	| "EnchantedFantasy"
	| "GoldenSunset"
	| "DarkHorror"
	| "CleanStudio"

export type AtmosphereConfig = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	ColorShift_Top: Color3,
	ColorShift_Bottom: Color3,
	GlobalShadows: boolean,
	ShadowSoftness: number,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
	ExposureCompensation: number,
	Atmosphere: {
		Density: number,
		Offset: number,
		Color: Color3,
		Decay: Color3,
		Glare: number,
		Haze: number,
	},
	Bloom: {
		Enabled: boolean,
		Intensity: number,
		Size: number,
		Threshold: number,
	},
	ColorCorrection: {
		Enabled: boolean,
		Brightness: number,
		Contrast: number,
		Saturation: number,
		TintColor: Color3,
	},
	SunRays: {
		Enabled: boolean,
		Intensity: number,
		Spread: number,
	},
}

local PRESETS: { [PresetName]: AtmosphereConfig } = {
	-- Visual vibrante, limpo e saturado (estilo Tactile Toy / Simulators / Obbies modernos)
	TactileToy = {
		ClockTime = 14.2,
		Brightness = 2.6,
		Ambient = Color3.fromRGB(115, 125, 150),
		OutdoorAmbient = Color3.fromRGB(150, 165, 190),
		ColorShift_Top = Color3.fromRGB(255, 248, 225),
		ColorShift_Bottom = Color3.fromRGB(110, 135, 175),
		GlobalShadows = true,
		ShadowSoftness = 0.25,
		EnvironmentDiffuseScale = 0.85,
		EnvironmentSpecularScale = 0.9,
		ExposureCompensation = 0.15,
		Atmosphere = {
			Density = 0.26,
			Offset = 0.15,
			Color = Color3.fromRGB(205, 230, 255),
			Decay = Color3.fromRGB(145, 185, 240),
			Glare = 0.1,
			Haze = 1.1,
		},
		Bloom = {
			Enabled = true,
			Intensity = 0.45,
			Size = 24,
			Threshold = 1.8,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = 0.03,
			Contrast = 0.14,
			Saturation = 0.25,
			TintColor = Color3.fromRGB(255, 253, 248),
		},
		SunRays = {
			Enabled = true,
			Intensity = 0.08,
			Spread = 0.6,
		},
	},

	-- Noite futurista com alto contraste e brilho neon intenso
	CyberpunkNeon = {
		ClockTime = 0.5,
		Brightness = 1.2,
		Ambient = Color3.fromRGB(28, 22, 52),
		OutdoorAmbient = Color3.fromRGB(45, 32, 80),
		ColorShift_Top = Color3.fromRGB(140, 60, 255),
		ColorShift_Bottom = Color3.fromRGB(0, 210, 255),
		GlobalShadows = true,
		ShadowSoftness = 0.15,
		EnvironmentDiffuseScale = 0.7,
		EnvironmentSpecularScale = 1.0,
		ExposureCompensation = 0.05,
		Atmosphere = {
			Density = 0.42,
			Offset = 0.1,
			Color = Color3.fromRGB(55, 30, 95),
			Decay = Color3.fromRGB(18, 12, 40),
			Glare = 0.35,
			Haze = 2.2,
		},
		Bloom = {
			Enabled = true,
			Intensity = 1.1,
			Size = 36,
			Threshold = 0.95,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = 0.0,
			Contrast = 0.22,
			Saturation = 0.3,
			TintColor = Color3.fromRGB(238, 232, 255),
		},
		SunRays = {
			Enabled = false,
			Intensity = 0,
			Spread = 0,
		},
	},

	-- Atmosfera mágica/RPG com luz dourada suave e neblina mística
	EnchantedFantasy = {
		ClockTime = 16.5,
		Brightness = 2.4,
		Ambient = Color3.fromRGB(95, 85, 130),
		OutdoorAmbient = Color3.fromRGB(130, 120, 175),
		ColorShift_Top = Color3.fromRGB(255, 220, 170),
		ColorShift_Bottom = Color3.fromRGB(95, 140, 210),
		GlobalShadows = true,
		ShadowSoftness = 0.35,
		EnvironmentDiffuseScale = 0.9,
		EnvironmentSpecularScale = 0.85,
		ExposureCompensation = 0.1,
		Atmosphere = {
			Density = 0.35,
			Offset = 0.2,
			Color = Color3.fromRGB(230, 200, 255),
			Decay = Color3.fromRGB(120, 95, 175),
			Glare = 0.25,
			Haze = 1.8,
		},
		Bloom = {
			Enabled = true,
			Intensity = 0.65,
			Size = 28,
			Threshold = 1.3,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = 0.02,
			Contrast = 0.12,
			Saturation = 0.18,
			TintColor = Color3.fromRGB(255, 246, 252),
		},
		SunRays = {
			Enabled = true,
			Intensity = 0.16,
			Spread = 0.85,
		},
	},

	-- Pôr do sol cinematográfico alaranjado/dourado
	GoldenSunset = {
		ClockTime = 17.6,
		Brightness = 2.2,
		Ambient = Color3.fromRGB(110, 75, 70),
		OutdoorAmbient = Color3.fromRGB(155, 105, 90),
		ColorShift_Top = Color3.fromRGB(255, 165, 95),
		ColorShift_Bottom = Color3.fromRGB(85, 60, 95),
		GlobalShadows = true,
		ShadowSoftness = 0.4,
		EnvironmentDiffuseScale = 0.8,
		EnvironmentSpecularScale = 0.95,
		ExposureCompensation = 0.1,
		Atmosphere = {
			Density = 0.38,
			Offset = 0.25,
			Color = Color3.fromRGB(255, 170, 115),
			Decay = Color3.fromRGB(130, 65, 90),
			Glare = 0.4,
			Haze = 2.4,
		},
		Bloom = {
			Enabled = true,
			Intensity = 0.55,
			Size = 26,
			Threshold = 1.4,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = 0.01,
			Contrast = 0.15,
			Saturation = 0.16,
			TintColor = Color3.fromRGB(255, 238, 224),
		},
		SunRays = {
			Enabled = true,
			Intensity = 0.22,
			Spread = 0.9,
		},
	},

	-- Terror / Suspense com neblina densa e baixa saturação
	DarkHorror = {
		ClockTime = 21.0,
		Brightness = 0.6,
		Ambient = Color3.fromRGB(18, 22, 26),
		OutdoorAmbient = Color3.fromRGB(28, 34, 40),
		ColorShift_Top = Color3.fromRGB(60, 75, 85),
		ColorShift_Bottom = Color3.fromRGB(15, 20, 25),
		GlobalShadows = true,
		ShadowSoftness = 0.5,
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.4,
		ExposureCompensation = -0.25,
		Atmosphere = {
			Density = 0.68,
			Offset = 0.05,
			Color = Color3.fromRGB(45, 52, 58),
			Decay = Color3.fromRGB(18, 22, 26),
			Glare = 0.0,
			Haze = 4.0,
		},
		Bloom = {
			Enabled = true,
			Intensity = 0.3,
			Size = 18,
			Threshold = 1.5,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = -0.04,
			Contrast = 0.2,
			Saturation = -0.35,
			TintColor = Color3.fromRGB(215, 228, 235),
		},
		SunRays = {
			Enabled = false,
			Intensity = 0,
			Spread = 0,
		},
	},

	-- Iluminação neutra de estúdio para prototipagem rápida
	CleanStudio = {
		ClockTime = 13.5,
		Brightness = 2.0,
		Ambient = Color3.fromRGB(135, 138, 145),
		OutdoorAmbient = Color3.fromRGB(165, 170, 180),
		ColorShift_Top = Color3.fromRGB(255, 255, 255),
		ColorShift_Bottom = Color3.fromRGB(140, 145, 155),
		GlobalShadows = true,
		ShadowSoftness = 0.2,
		EnvironmentDiffuseScale = 0.75,
		EnvironmentSpecularScale = 0.75,
		ExposureCompensation = 0.0,
		Atmosphere = {
			Density = 0.2,
			Offset = 0.1,
			Color = Color3.fromRGB(215, 230, 250),
			Decay = Color3.fromRGB(170, 195, 225),
			Glare = 0.0,
			Haze = 0.8,
		},
		Bloom = {
			Enabled = true,
			Intensity = 0.25,
			Size = 20,
			Threshold = 2.0,
		},
		ColorCorrection = {
			Enabled = true,
			Brightness = 0.0,
			Contrast = 0.06,
			Saturation = 0.08,
			TintColor = Color3.fromRGB(255, 255, 255),
		},
		SunRays = {
			Enabled = false,
			Intensity = 0,
			Spread = 0,
		},
	},
}

local AtmospherePresets = {}

local function getOrCreateEffect<T>(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

function AtmospherePresets.apply(presetName: PresetName, transitionDuration: number?)
	local cfg = PRESETS[presetName]
	if not cfg then
		warn("[AtmospherePresets] Preset desconhecido:", presetName)
		return
	end

	local atmo = getOrCreateEffect("Atmosphere", "MasterAtmosphere") :: Atmosphere
	local bloom = getOrCreateEffect("BloomEffect", "MasterBloom") :: BloomEffect
	local cc = getOrCreateEffect("ColorCorrectionEffect", "MasterColorCorrection") :: ColorCorrectionEffect
	local sunRays = getOrCreateEffect("SunRaysEffect", "MasterSunRays") :: SunRaysEffect

	Lighting.GlobalShadows = cfg.GlobalShadows
	Lighting.ShadowSoftness = cfg.ShadowSoftness

	bloom.Enabled = cfg.Bloom.Enabled
	cc.Enabled = cfg.ColorCorrection.Enabled
	sunRays.Enabled = cfg.SunRays.Enabled

	if transitionDuration and transitionDuration > 0 then
		local info = TweenInfo.new(transitionDuration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		TweenService:Create(Lighting, info, {
			ClockTime = cfg.ClockTime,
			Brightness = cfg.Brightness,
			Ambient = cfg.Ambient,
			OutdoorAmbient = cfg.OutdoorAmbient,
			ColorShift_Top = cfg.ColorShift_Top,
			ColorShift_Bottom = cfg.ColorShift_Bottom,
			EnvironmentDiffuseScale = cfg.EnvironmentDiffuseScale,
			EnvironmentSpecularScale = cfg.EnvironmentSpecularScale,
			ExposureCompensation = cfg.ExposureCompensation,
		}):Play()

		TweenService:Create(atmo, info, {
			Density = cfg.Atmosphere.Density,
			Offset = cfg.Atmosphere.Offset,
			Color = cfg.Atmosphere.Color,
			Decay = cfg.Atmosphere.Decay,
			Glare = cfg.Atmosphere.Glare,
			Haze = cfg.Atmosphere.Haze,
		}):Play()

		TweenService:Create(bloom, info, {
			Intensity = cfg.Bloom.Intensity,
			Size = cfg.Bloom.Size,
			Threshold = cfg.Bloom.Threshold,
		}):Play()

		TweenService:Create(cc, info, {
			Brightness = cfg.ColorCorrection.Brightness,
			Contrast = cfg.ColorCorrection.Contrast,
			Saturation = cfg.ColorCorrection.Saturation,
			TintColor = cfg.ColorCorrection.TintColor,
		}):Play()

		TweenService:Create(sunRays, info, {
			Intensity = cfg.SunRays.Intensity,
			Spread = cfg.SunRays.Spread,
		}):Play()
	else
		Lighting.ClockTime = cfg.ClockTime
		Lighting.Brightness = cfg.Brightness
		Lighting.Ambient = cfg.Ambient
		Lighting.OutdoorAmbient = cfg.OutdoorAmbient
		Lighting.ColorShift_Top = cfg.ColorShift_Top
		Lighting.ColorShift_Bottom = cfg.ColorShift_Bottom
		Lighting.EnvironmentDiffuseScale = cfg.EnvironmentDiffuseScale
		Lighting.EnvironmentSpecularScale = cfg.EnvironmentSpecularScale
		Lighting.ExposureCompensation = cfg.ExposureCompensation

		atmo.Density = cfg.Atmosphere.Density
		atmo.Offset = cfg.Atmosphere.Offset
		atmo.Color = cfg.Atmosphere.Color
		atmo.Decay = cfg.Atmosphere.Decay
		atmo.Glare = cfg.Atmosphere.Glare
		atmo.Haze = cfg.Atmosphere.Haze

		bloom.Intensity = cfg.Bloom.Intensity
		bloom.Size = cfg.Bloom.Size
		bloom.Threshold = cfg.Bloom.Threshold

		cc.Brightness = cfg.ColorCorrection.Brightness
		cc.Contrast = cfg.ColorCorrection.Contrast
		cc.Saturation = cfg.ColorCorrection.Saturation
		cc.TintColor = cfg.ColorCorrection.TintColor

		sunRays.Intensity = cfg.SunRays.Intensity
		sunRays.Spread = cfg.SunRays.Spread
	end
end

function AtmospherePresets.getPresetNames(): { PresetName }
	return {
		"TactileToy",
		"CyberpunkNeon",
		"EnchantedFantasy",
		"GoldenSunset",
		"DarkHorror",
		"CleanStudio",
	}
end

return AtmospherePresets
