--!strict
-- Trace the Relay symbols. Shape glyph + word, so the code never depends on colour alone.
local Hash = require(script.Parent.Hash)
local Symbols = {}

Symbols.LIST = {
	{ glyph = "◆", word = "DIAMOND" }, { glyph = "●", word = "CIRCLE" }, { glyph = "▲", word = "TRIANGLE" },
	{ glyph = "■", word = "SQUARE" }, { glyph = "✚", word = "CROSS" }, { glyph = "★", word = "STAR" },
}

-- Three symbols from the task stream (stream 3), independent of layout and decor picks.
function Symbols.codeFor(districtSeed: number): { number }
	local s = Hash.streamSeed(districtSeed, 3, 0, 0)
	return { 1 + Hash.pick(s, 1, 0, 0, 6), 1 + Hash.pick(s, 2, 0, 0, 6), 1 + Hash.pick(s, 3, 0, 0, 6) }
end

function Symbols.label(i: number): string
	local e = Symbols.LIST[i]
	return if e then e.glyph .. " " .. e.word else "?"
end

function Symbols.render(code: { number }): string
	local parts = {}
	for _, i in ipairs(code) do table.insert(parts, Symbols.label(i)) end
	return table.concat(parts, "   ")
end

return Symbols
