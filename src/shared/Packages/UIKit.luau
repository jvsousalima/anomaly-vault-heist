--!strict
-- UIKit.luau
-- Kit de componentes de interface Tátil / Neobrutalista com física de mola e feedback sonoro integrado.

local TweenService = game:GetService("TweenService")
local SoundVFXLibrary = require(script.Parent:WaitForChild("SoundVFXLibrary"))

export type TactileButtonSpec = {
	Name: string?,
	Text: string,
	Size: UDim2,
	Position: UDim2,
	AnchorPoint: Vector2?,
	BackgroundColor: Color3?,
	TextColor: Color3?,
	ShadowOffset: number?,
	CornerRadius: number?,
	Parent: Instance,
	OnActivated: (() -> ())?,
}

local PALETTE = {
	CreamBg = Color3.fromRGB(255, 253, 245),
	InkBlack = Color3.fromRGB(20, 20, 24),
	HazardYellow = Color3.fromRGB(255, 208, 38),
	AlertRed = Color3.fromRGB(255, 59, 48),
	AcidGreen = Color3.fromRGB(46, 213, 115),
	ToyBlue = Color3.fromRGB(30, 144, 255),
	RoyalPurple = Color3.fromRGB(155, 89, 182),
	PureWhite = Color3.fromRGB(255, 255, 255),
}

local UIKit = {
	Palette = PALETTE,
}

-- Cria um botão tátil com camada de sombra sólida 3D, borda grossa e animação de clique
function UIKit.createTactileButton(spec: TactileButtonSpec): (Frame, TextButton)
	local shadowDepth = spec.ShadowOffset or 6
	local radius = spec.CornerRadius or 14
	local bgColor = spec.BackgroundColor or PALETTE.HazardYellow
	local txtColor = spec.TextColor or PALETTE.InkBlack

	local wrapper = Instance.new("Frame")
	wrapper.Name = (spec.Name or "TactileButton") .. "_Wrapper"
	wrapper.Size = spec.Size
	wrapper.Position = spec.Position
	wrapper.AnchorPoint = spec.AnchorPoint or Vector2.new(0.5, 0.5)
	wrapper.BackgroundTransparency = 1
	wrapper.Parent = spec.Parent

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = wrapper

	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(0, shadowDepth)
	shadow.BackgroundColor3 = PALETTE.InkBlack
	shadow.BorderSizePixel = 0
	shadow.Parent = wrapper

	local shadowCorner = Instance.new("UICorner")
	shadowCorner.CornerRadius = UDim.new(0, radius)
	shadowCorner.Parent = shadow

	local btn = Instance.new("TextButton")
	btn.Name = spec.Name or "ButtonFace"
	btn.Size = UDim2.fromScale(1, 1)
	btn.Position = UDim2.fromOffset(0, 0)
	btn.BackgroundColor3 = bgColor
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.FredokaOne
	btn.Text = spec.Text
	btn.TextColor3 = txtColor
	btn.TextScaled = true
	btn.Parent = wrapper

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = PALETTE.InkBlack
	stroke.Thickness = 3.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	btn.MouseEnter:Connect(function()
		SoundVFXLibrary.play2D("Hover", 0.25, 1.05, 0.04)
		TweenService:Create(uiScale, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1.05,
		}):Play()
	end)

	btn.MouseLeave:Connect(function()
		TweenService:Create(uiScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.0,
		}):Play()
		TweenService:Create(btn, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
		}):Play()
	end)

	btn.MouseButton1Down:Connect(function()
		SoundVFXLibrary.play2D("Click", 0.45, 0.95, 0.05)
		TweenService:Create(btn, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, shadowDepth),
		}):Play()
	end)

	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
		}):Play()
	end)

	if spec.OnActivated then
		btn.Activated:Connect(spec.OnActivated)
	end

	return wrapper, btn
end

-- Exibe uma notificação estilo Toast animada no topo da tela
function UIKit.showToast(parentGui: ScreenGui, message: string, bgColor: Color3?, duration: number?)
	local toast = Instance.new("Frame")
	toast.Name = "TactileToast"
	toast.Size = UDim2.fromOffset(380, 52)
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, -70)
	toast.BackgroundColor3 = bgColor or PALETTE.AcidGreen
	toast.Parent = parentGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = toast

	local stroke = Instance.new("UIStroke")
	stroke.Color = PALETTE.InkBlack
	stroke.Thickness = 3.5
	stroke.Parent = toast

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = message
	lbl.TextColor3 = PALETTE.InkBlack
	lbl.TextScaled = true
	lbl.Parent = toast

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = lbl

	TweenService:Create(toast, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 22),
	}):Play()

	task.delay(duration or 2.4, function()
		if not toast.Parent then
			return
		end
		local out = TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0, -80),
		})
		out:Play()
		out.Completed:Connect(function()
			toast:Destroy()
		end)
	end)
end

return UIKit
