--!strict
-- Bit-exact Luau port of the hash / value noise / cellular edge in free-run-layout.js.
-- Layout parity with the JS reference is checked by Tests.layoutParity.
local Hash = {}

local M32 = 4294967296
local bxor, rshift = bit32.bxor, bit32.rshift

local function u32(x: number): number
	return x % M32
end

-- Math.imul: low 32 bits of a*b, split into 16-bit halves so doubles stay exact.
local function imul(a: number, b: number): number
	a, b = u32(a), u32(b)
	local aL, aH = a % 65536, a // 65536
	local bL, bH = b % 65536, b // 65536
	return (aL * bL + ((aH * bL + aL * bH) % 65536) * 65536) % M32
end
Hash.imul = imul

function Hash.hash(seed: number, a: number, b: number, channel: number): number
	local h = bxor(u32(seed), imul(a, 0x9e3779b1), imul(b, 0x85ebca6b), imul(channel, 0xc2b2ae35))
	h = imul(bxor(h, rshift(h, 16)), 0x7feb352d)
	h = imul(bxor(h, rshift(h, 15)), 0x846ca68b)
	return bxor(h, rshift(h, 16)) / M32
end
local hash = Hash.hash

-- Integer in [0, n) from a hash channel.
function Hash.pick(seed: number, a: number, b: number, channel: number, n: number): number
	return math.floor(hash(seed, a, b, channel) * n)
end

function Hash.valueNoise(seed: number, x: number, y: number): number
	local left, top = math.floor(x), math.floor(y)
	local function fade(t: number) return t * t * (3 - 2 * t) end
	local function lerp(a: number, b: number, t: number) return a + (b - a) * t end
	local dx, dy = fade(x - left), fade(y - top)
	return lerp(
		lerp(hash(seed, left, top, 0), hash(seed, left + 1, top, 0), dx),
		lerp(hash(seed, left, top + 1, 0), hash(seed, left + 1, top + 1, 0), dx),
		dy
	)
end

function Hash.cellularEdge(seed: number, x: number, y: number): number
	local col, row = math.floor(x / 3), math.floor(y / 3)
	local first, second = math.huge, math.huge
	for cy = row - 2, row + 2 do
		for cx = col - 2, col + 2 do
			local dx = x / 3 - cx - hash(seed, cx, cy, 1)
			local dy = y / 3 - cy - hash(seed, cx, cy, 2)
			local distance = math.sqrt(dx * dx + dy * dy)
			if distance < first then
				second = first
				first = distance
			elseif distance < second then
				second = distance
			end
		end
	end
	return 1 - math.min(1, (second - first) * 1.7)
end

-- Stable 32-bit seed for a named stream, so layout, decor, events and audio never share randomness.
function Hash.streamSeed(seed: number, stream: number, a: number, b: number): number
	return math.floor(hash(seed, a, b, 1000 + stream) * M32)
end

return Hash
