-- Where the on-screen touch buttons go (RUN, LIGHT, JOURNAL...).
-- They sit in an arc around the default jump button, so the right thumb reaches all of them
-- without covering each other, the joystick or the camcorder readout. Positions are relative
-- to the bottom-right corner, so the top bar inset never shifts them.
--   local position, size = TouchLayout.slot(1) -- 1 = above jump (RUN), 2 = up-left (LIGHT), 3 = left (JOURNAL)

local TouchLayout = {}

local ANGLES = { 90, 142, 196 }

function TouchLayout.small()
	local viewport = workspace.CurrentCamera.ViewportSize
	return math.min(viewport.X, viewport.Y) <= 500
end

function TouchLayout.slot(index, scale)
	local small = TouchLayout.small()
	-- the default jump button's centre and size (PlayerModule's TouchJump)
	local jumpX, jumpY = if small then -60 else -110, if small then -55 else -150
	local jumpSize = if small then 70 else 120
	local d = math.floor((if small then 56 else 88) * (scale or 1))
	local gap = if small then 8 else 14
	local radius = jumpSize / 2 + gap + d / 2
	local angle = math.rad(ANGLES[index] or 90)
	local x = jumpX + math.cos(angle) * radius
	local y = jumpY - math.sin(angle) * radius
	return UDim2.new(1, math.floor(x), 1, math.floor(y)), UDim2.fromOffset(d, d)
end

return TouchLayout
