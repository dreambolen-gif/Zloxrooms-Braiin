-- V16 route control points, recovered from the chase scene's evaluated Blender transforms.
local LOCAL_POINTS = {
	Vector3.new(0, 0, 0),
	Vector3.new(0, 0, -21.42857),
	Vector3.new(0, 0, -42.85714),
	Vector3.new(0, 0, -64.28571),
	Vector3.new(0, 0, -85.71429),
	Vector3.new(2.78901, 0, -106.89891),
	Vector3.new(8.33513, 0, -127.59732),
	Vector3.new(13.88125, 0, -148.29573),
	Vector3.new(19.42737, 0, -168.99414),
	Vector3.new(24.97349, 0, -189.69255),
	Vector3.new(27.7625, 0, -210.87717),
	Vector3.new(27.7625, 0, -232.30574),
	Vector3.new(27.7625, 0, -253.73432),
	Vector3.new(27.7625, 0, -275.16289),
	Vector3.new(27.7625, 0, -296.59146),
	Vector3.new(24.97349, 0, -317.77608),
	Vector3.new(19.42737, 0, -338.47449),
	Vector3.new(13.88125, 0, -359.1729),
	Vector3.new(8.33513, 0, -379.87131),
	Vector3.new(5.54612, 0, -401.05594),
	Vector3.new(5.54612, 0, -422.48451),
	Vector3.new(5.54612, 0, -443.91308),
	Vector3.new(5.54612, 0, -465.34162),
	Vector3.new(5.54612, 0, -486.77019),
	Vector3.new(5.54612, 0, -508.19877),
	Vector3.new(8.33513, 0, -529.38341),
	Vector3.new(13.88125, 0, -550.08185),
	Vector3.new(19.42737, 0, -570.78029),
	Vector3.new(22.21638, 0, -591.96494),
	Vector3.new(22.21638, 0, -613.39351),
	Vector3.new(22.21638, 0, -634.82208)
}
local LOGICAL_EXIT = 1200
local Route = {}
Route.__index = Route

function Route.new(origin)
	local self = setmetatable({ origin = origin, segments = {} }, Route)
	local distance = 0
	for index = 1, #LOCAL_POINTS - 1 do
		local start = origin + LOCAL_POINTS[index]
		local finish = origin + LOCAL_POINTS[index + 1]
		local length = (finish - start).Magnitude
		local forward = (finish - start) / length
		self.segments[index] = {
			start = start, forward = forward, right = forward:Cross(Vector3.yAxis),
			distance = distance, length = length,
		}
		distance += length
	end
	self.studsPerUnit = distance / LOGICAL_EXIT
	return self
end

function Route:sample(x)
	local distance = x * self.studsPerUnit
	local segments = self.segments
	for index, segment in segments do
		if distance <= segment.distance + segment.length or index == #segments then
			return segment, segment.start + segment.forward * (distance - segment.distance)
		end
	end
	error("Kostco chase route has no segments")
end

function Route:world(x, y, z)
	local segment, center = self:sample(x)
	return center + Vector3.yAxis * y + segment.right * z
end

function Route:relative(position)
	local best, nearest, offset = math.huge, 0, 0
	local flat = Vector3.new(position.X, self.origin.Y, position.Z)
	for index, segment in self.segments do
		local along = (flat - segment.start):Dot(segment.forward)
		if index > 1 then along = math.max(0, along) end
		if index < #self.segments then along = math.min(segment.length, along) end
		local delta = flat - (segment.start + segment.forward * along)
		local distance2 = delta:Dot(delta)
		if distance2 < best then
			best = distance2
			nearest = (segment.distance + along) / self.studsPerUnit
			offset = delta:Dot(segment.right)
		end
	end
	return Vector3.new(nearest, position.Y - self.origin.Y, offset)
end

function Route:forward(x)
	-- Average around a module seam so the first-person camera doesn't snap at a turn.
	return (self:world(x + 2, 0, 0) - self:world(x - 2, 0, 0)).Unit
end

return Route
