-- CameraShaker.luau
-- Baseado em Sleitnick/RbxCameraShaker: Tremor de câmera 3D com Ruído de Perlin (Posição + Rotação + Sustain)

local RunService = game:GetService("RunService")

local CameraShaker = {}
CameraShaker.__index = CameraShaker

local ShakeInstance = {}
ShakeInstance.__index = ShakeInstance

function ShakeInstance.new(magnitude, roughness, fadeInTime, fadeOutTime, posInfluence, rotInfluence)
	local self = setmetatable({}, ShakeInstance)
	self.Magnitude = magnitude or 1
	self.Roughness = roughness or 1
	self.FadeInDuration = fadeInTime or 0
	self.FadeOutDuration = fadeOutTime or 0.5
	self.PosInfluence = posInfluence or Vector3.new(0.25, 0.25, 0.25)
	self.RotInfluence = rotInfluence or Vector3.new(1, 1, 1)
	self.Sustain = false
	self.currentFadeTime = (fadeInTime and fadeInTime > 0) and 0 or 1
	self.tick = Random.new():NextNumber(-100, 100)
	self.sustainTime = 0
	self.fadingIn = (fadeInTime and fadeInTime > 0)
	self.fadingOut = not self.fadingIn
	return self
end

function ShakeInstance:UpdateShake(dt)
	local _tick = self.tick
	local currentFade = self.currentFadeTime

	if self.fadingIn then
		if self.FadeInDuration > 0 then
			currentFade = math.min(1, currentFade + (dt / self.FadeInDuration))
		else
			currentFade = 1
		end
		if currentFade >= 1 then
			self.fadingIn = false
			if not self.Sustain and self.sustainTime <= 0 then
				self.fadingOut = true
			end
		end
	elseif self.sustainTime > 0 then
		self.sustainTime = self.sustainTime - dt
		if self.sustainTime <= 0 and not self.Sustain then
			self.fadingOut = true
		end
	elseif self.fadingOut and not self.Sustain then
		if self.FadeOutDuration > 0 then
			currentFade = math.max(0, currentFade - (dt / self.FadeOutDuration))
		else
			currentFade = 0
		end
	end

	self.currentFadeTime = currentFade
	self.tick = _tick + (dt * self.Roughness)

	local offset = Vector3.new(
		math.noise(_tick, 0) * 0.5,
		math.noise(0, _tick) * 0.5,
		math.noise(_tick, _tick) * 0.5
	)

	return offset * self.Magnitude * currentFade
end

function ShakeInstance:IsDead()
	return (not self.fadingIn) and (not self.Sustain) and (self.sustainTime <= 0) and (self.currentFadeTime <= 0)
end

-- Presets estilo Sleitnick/RbxCameraShaker
CameraShaker.Presets = {
	Bump = function()
		return ShakeInstance.new(2.2, 4, 0.05, 0.45, Vector3.new(0.15, 0.15, 0.15), Vector3.new(1.2, 1, 1.2))
	end,
	Explosion = function()
		return ShakeInstance.new(5.5, 10, 0, 0.85, Vector3.new(0.35, 0.45, 0.35), Vector3.new(2.8, 1.8, 2.2))
	end,
	Earthquake = function()
		local s = ShakeInstance.new(1.8, 6, 0.15, 1.1, Vector3.new(0.3, 0.5, 0.3), Vector3.new(1.5, 1.2, 1.5))
		s.sustainTime = 0.4
		return s
	end,
	MagicCast = function(power)
		local p = power or 1
		return ShakeInstance.new(2.0 * p, 8, 0.02, 0.42, Vector3.new(0.2, 0.2, 0.2), Vector3.new(1.4 * p, 1.1 * p, 1.4 * p))
	end,
	DevilUnion = function()
		local s = ShakeInstance.new(4.8, 12, 0.08, 1.2, Vector3.new(0.4, 0.5, 0.4), Vector3.new(3.0, 2.0, 2.5))
		s.sustainTime = 0.35
		return s
	end,
}

function CameraShaker.new(renderPriority, callback)
	local self = setmetatable({}, CameraShaker)
	self._running = false
	self._renderName = "RbxCameraShaker_" .. tostring(math.random(10000, 99999))
	self._renderPriority = renderPriority or Enum.RenderPriority.Camera.Value + 1
	self._callback = callback
	self._instances = {}
	return self
end

function CameraShaker:Start()
	if self._running then return end
	self._running = true

	RunService:BindToRenderStep(self._renderName, self._renderPriority, function(dt)
		local posAdd = Vector3.zero
		local rotAdd = Vector3.zero

		for i = #self._instances, 1, -1 do
			local inst = self._instances[i]
			local state = inst:UpdateShake(dt)
			posAdd = posAdd + (state * inst.PosInfluence)
			rotAdd = rotAdd + (state * inst.RotInfluence)

			if inst:IsDead() then
				table.remove(self._instances, i)
			end
		end

		if posAdd.Magnitude > 0.0001 or rotAdd.Magnitude > 0.0001 then
			local shakeCF = CFrame.new(posAdd)
				* CFrame.Angles(math.rad(rotAdd.X), math.rad(rotAdd.Y), math.rad(rotAdd.Z))
			self._callback(shakeCF)
		end
	end)
end

function CameraShaker:Stop()
	if not self._running then return end
	self._running = false
	RunService:UnbindFromRenderStep(self._renderName)
end

function CameraShaker:Shake(shakeInstance)
	table.insert(self._instances, shakeInstance)
	return shakeInstance
end

function CameraShaker:ShakeOnce(magnitude, roughness, fadeInTime, fadeOutTime, posInfluence, rotInfluence)
	local inst = ShakeInstance.new(magnitude, roughness, fadeInTime, fadeOutTime, posInfluence, rotInfluence)
	table.insert(self._instances, inst)
	return inst
end

function CameraShaker:ShakeSustain(shakeInstance)
	shakeInstance.Sustain = true
	table.insert(self._instances, shakeInstance)
	return shakeInstance
end

return CameraShaker
