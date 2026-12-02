-- Spring.luau
-- Motor de Física de Mola (Estilo Elttob/Fusion & Spr) para animações elásticas de UI, barras e câmera Parallax

local TweenService = game:GetService("TweenService")

local Spring = {}
Spring.__index = Spring

function Spring.new(initialValue, damping, frequency)
	local self = setmetatable({}, Spring)
	self.Target = initialValue
	self.Position = initialValue
	self.Velocity = (typeof(initialValue) == "Vector3" and Vector3.zero)
		or (typeof(initialValue) == "Vector2" and Vector2.zero)
		or 0
	self.Damping = damping or 0.72
	self.Frequency = frequency or 14
	return self
end

function Spring:Step(dt)
	dt = math.min(dt, 0.05)
	local f = self.Frequency * 2 * math.pi
	local g = self.Target
	local p = self.Position
	local v = self.Velocity

	local accel = (g - p) * (f * f) - (v * (2 * self.Damping * f))
	self.Velocity = v + accel * dt
	self.Position = p + self.Velocity * dt
	return self.Position
end

function Spring:Impulse(velocityBoost)
	self.Velocity = self.Velocity + velocityBoost
end

function Spring:SetTarget(newTarget)
	self.Target = newTarget
end

-- Utilitários de animação estilo Genshin Impact para elementos de UI
function Spring.BindHoverScale(guiObject, hoverScale, pressScale)
	local uiScale = guiObject:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Scale = 1
		uiScale.Parent = guiObject
	end

	local hScale = hoverScale or 1.08
	local pScale = pressScale or 0.92

	guiObject.MouseEnter:Connect(function()
		TweenService:Create(uiScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = hScale,
		}):Play()
	end)

	guiObject.MouseLeave:Connect(function()
		TweenService:Create(uiScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	end)

	if guiObject:IsA("GuiButton") then
		guiObject.MouseButton1Down:Connect(function()
			TweenService:Create(uiScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Scale = pScale,
			}):Play()
		end)
		guiObject.MouseButton1Up:Connect(function()
			TweenService:Create(uiScale, TweenInfo.new(0.24, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
				Scale = hScale,
			}):Play()
		end)
	end

	return uiScale
end

function Spring.PulseScale(guiObject, peakScale, duration)
	local uiScale = guiObject:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Scale = 1
		uiScale.Parent = guiObject
	end
	uiScale.Scale = peakScale or 1.18
	TweenService:Create(uiScale, TweenInfo.new(duration or 0.32, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
end

function Spring.SmoothBar(fillFrame, trailFrame, targetRatio)
	targetRatio = math.clamp(targetRatio, 0, 1)
	TweenService:Create(fillFrame, TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = UDim2.new(targetRatio, 0, 1, 0),
	}):Play()

	if trailFrame then
		task.delay(0.18, function()
			if trailFrame and trailFrame.Parent then
				TweenService:Create(trailFrame, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
					Size = UDim2.new(targetRatio, 0, 1, 0),
				}):Play()
			end
		end)
	end
end

return Spring
