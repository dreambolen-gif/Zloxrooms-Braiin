local a = script.Parent
local b = script.Parent.Parent.no

while true do
	wait(5)
	a.Transparency = 1
	b.Transparency = 0
	wait(1)
	a.Transparency = 0
	b.Transparency = 0.5
	wait(0.5)
	a.Transparency = 1
	b.Transparency = 0
	wait(0.1)
	a.Transparency = 0
	b.Transparency = 0.5
	wait(0.1)
	a.Transparency = 1
	b.Transparency = 0
	wait(0.7)
	a.Transparency = 0
	b.Transparency = 0.5
end