--!strict
-- Per-key token-bucket rate limiter. Pure Luau (works in both Roblox and Lune).

type Bucket = {
	tokens: number,
	lastRefill: number,
}

export type Limiter = {
	allow: (self: Limiter, key: unknown, now: number?) -> boolean,
	clear: (self: Limiter, key: unknown) -> (),
}

type LimiterData = {
	_capacity: number,
	_refillPerSec: number,
	_buckets: { [unknown]: Bucket? },
}

type LimiterImpl = LimiterData & Limiter & {
	__index: LimiterImpl,
}

local RateLimiter = {}
local LimiterMetatable: LimiterImpl = {} :: LimiterImpl
LimiterMetatable.__index = LimiterMetatable

local function isPositiveFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value > 0
end

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function RateLimiter.new(capacity: number, refillPerSec: number): Limiter
	if not isPositiveFinite(capacity) then
		error("RateLimiter.new: capacity must be a finite positive number", 2)
	end
	if not isPositiveFinite(refillPerSec) then
		error("RateLimiter.new: refillPerSec must be a finite positive number", 2)
	end

	local self: LimiterData = {
		_capacity = capacity,
		_refillPerSec = refillPerSec,
		_buckets = {},
	}
	return setmetatable(self, LimiterMetatable) :: Limiter
end

function LimiterMetatable:allow(key: unknown, now: number?): boolean
	if key == nil then
		return false
	end

	local timestamp = if now ~= nil then now else os.clock()
	if not isFinite(timestamp) then
		return false
	end

	local bucket = self._buckets[key]
	if bucket == nil then
		bucket = {
			tokens = self._capacity,
			lastRefill = timestamp,
		}
		self._buckets[key] = bucket
	else
		local elapsed = timestamp - bucket.lastRefill
		if elapsed > 0 then
			bucket.tokens = math.min(self._capacity, bucket.tokens + elapsed * self._refillPerSec)
			bucket.lastRefill = timestamp
		end
	end

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end

	return false
end

function LimiterMetatable:clear(key: unknown): ()
	if key == nil then
		return
	end
	self._buckets[key] = nil
end

return table.freeze(RateLimiter)
