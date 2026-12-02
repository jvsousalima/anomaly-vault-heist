-- Trove.luau
-- Baseado em Sleitnick/Trove (Knit): Gerenciador profissional de memória, conexões, instâncias e partículas para zero lag

local RunService = game:GetService("RunService")

local FN_MARKER = newproxy()
local THREAD_MARKER = newproxy()

local Trove = {}
Trove.__index = Trove

local function GetObjectCleanupFunction(object, cleanupMethod)
	local t = typeof(object)
	if t == "function" then
		return FN_MARKER
	elseif t == "thread" then
		return THREAD_MARKER
	end
	if cleanupMethod then
		return cleanupMethod
	end
	if t == "Instance" then
		return "Destroy"
	elseif t == "RBXScriptConnection" then
		return "Disconnect"
	elseif t == "table" then
		if type(object.Destroy) == "function" then
			return "Destroy"
		elseif type(object.Disconnect) == "function" then
			return "Disconnect"
		elseif type(object.Clean) == "function" then
			return "Clean"
		end
	end
	error("Não foi possível rastrear objeto no Trove: " .. tostring(object), 3)
end

function Trove.new()
	local self = setmetatable({}, Trove)
	self._objects = {}
	self._cleaning = false
	return self
end

function Trove:Extend()
	if self._cleaning then
		error("Não é possível estender Trove durante limpeza", 2)
	end
	return self:Construct(Trove)
end

function Trove:Clone(instance)
	if self._cleaning then
		error("Não é possível clonar durante limpeza", 2)
	end
	return self:Add(instance:Clone())
end

function Trove:Construct(class, ...)
	if self._cleaning then
		error("Não é possível construir durante limpeza", 2)
	end
	local object = nil
	local t = type(class)
	if t == "table" then
		object = class.new(...)
	elseif t == "function" then
		object = class(...)
	end
	return self:Add(object)
end

function Trove:Connect(signal, fn)
	if self._cleaning then
		error("Não é possível conectar sinal durante limpeza", 2)
	end
	return self:Add(signal:Connect(fn))
end

function Trove:BindToRenderStep(name, priority, fn)
	if self._cleaning then
		error("Não é possível fazer BindToRenderStep durante limpeza", 2)
	end
	RunService:BindToRenderStep(name, priority, fn)
	self:Add(function()
		RunService:UnbindFromRenderStep(name)
	end)
end

function Trove:Add(object, cleanupMethod)
	if self._cleaning then
		error("Não é possível adicionar objeto durante limpeza", 2)
	end
	local cleanup = GetObjectCleanupFunction(object, cleanupMethod)
	table.insert(self._objects, { object, cleanup })
	return object
end

function Trove:Remove(object)
	if self._cleaning then
		return false
	end
	local objects = self._objects
	for i = #objects, 1, -1 do
		local obj = objects[i]
		if obj[1] == object then
			table.remove(objects, i)
			self:_cleanupObject(obj[1], obj[2])
			return true
		end
	end
	return false
end

function Trove:_cleanupObject(object, cleanupMethod)
	if cleanupMethod == FN_MARKER then
		object()
	elseif cleanupMethod == THREAD_MARKER then
		pcall(task.cancel, object)
	else
		local ok, _ = pcall(function()
			object[cleanupMethod](object)
		end)
		if not ok then
			pcall(function()
				if typeof(object) == "Instance" then
					object:Destroy()
				end
			end)
		end
	end
end

function Trove:Clean()
	if self._cleaning then
		return
	end
	self._cleaning = true
	for _, obj in ipairs(self._objects) do
		self:_cleanupObject(obj[1], obj[2])
	end
	table.clear(self._objects)
	self._cleaning = false
end

function Trove:AttachToInstance(instance)
	if self._cleaning then
		error("Não é possível anexar durante limpeza", 2)
	end
	if not instance:IsDescendantOf(game) then
		error("Instância não está na árvore do jogo", 2)
	end
	return self:Connect(instance.Destroying, function()
		self:Destroy()
	end)
end

function Trove:Destroy()
	self:Clean()
end

return Trove
