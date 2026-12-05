-- The Facility Archive pages on the lobby's computers. Everything is drawn on the monitor. Article
-- text comes from the server one page at a time, so sealed records are never on this client.

local Players = game:GetService("Players")

local Lobby = script.Parent
local UI = require(Lobby:WaitForChild("UI"))
local C = UI.C
local LEFT, RIGHT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local player = Players.LocalPlayer

local STATUS = {
	confirmed = { "CONFIRMED", C.green },
	reported = { "REPORTED", C.amber },
	theory = { "UNVERIFIED", C.red },
	sealed = { "SEALED", C.faint },
}

-- Phones see the monitor small, so the archive uses bigger type there.
local function compact()
	return workspace.CurrentCamera.ViewportSize.Y < 520
end

local Wiki = {}
local api = nil
local remote = nil

local function ask(action, value)
	remote = remote or Lobby:WaitForChild("Remotes"):WaitForChild("Wiki", 10)
	if not remote then
		return nil
	end
	local ok, reply = pcall(function()
		return remote:InvokeServer(action, value)
	end)
	return if ok then reply else nil
end

local function stateOf(term)
	term.wiki = term.wiki or { category = "start", page = 1, cache = {}, trail = {}, spot = 0 }
	return term.wiki
end

local function loadIndex(term, w)
	if w.loading then
		return
	end
	w.loading = true
	task.spawn(function()
		local reply = ask("index")
		w.loading = false
		if reply and reply.ok then
			w.index = reply
			w.failed = false
		else
			w.failed = true
		end
		if term.page == "wiki" then
			api.render(term)
		end
	end)
end

local function rowsFor(w)
	if w.results then
		return w.results
	end
	local rows = {}
	for _, row in w.index.rows do
		if w.category == "discoveries" then
			if row.discovered or row.locked then
				table.insert(rows, row)
			end
		elseif row.category == w.category then
			table.insert(rows, row)
		end
	end
	return rows
end

local function openEntry(term, id, fromTrail)
	local w = stateOf(term)
	if not fromTrail then
		for i = #w.trail, w.spot + 1, -1 do
			w.trail[i] = nil
		end
		table.insert(w.trail, id)
		w.spot = #w.trail
	end
	api.go(term, "wikiEntry", { id = id })
	if not w.cache[id] then
		task.spawn(function()
			local reply = ask("entry", id)
			if reply and reply.ok then
				w.cache[id] = reply
			else
				w.cache[id] = { ok = false }
			end
			if term.page == "wikiEntry" and term.pageData.id == id then
				api.render(term, true)
			end
		end)
	end
end

function Wiki.back(term)
	local w = stateOf(term)
	if w.spot > 1 then
		w.spot -= 1
		openEntry(term, w.trail[w.spot], true)
	else
		w.spot = 0
		table.clear(w.trail)
		api.go(term, "wiki")
	end
end

local function forward(term)
	local w = stateOf(term)
	if w.spot < #w.trail then
		w.spot += 1
		openEntry(term, w.trail[w.spot], true)
	end
end

local function runSearch(term, w, text)
	text = string.sub(text, 1, 40)
	if not string.find(text, "%w") then
		w.query, w.results = nil, nil
		api.render(term)
		return
	end
	w.query = text
	w.page = 1
	task.spawn(function()
		local reply = ask("search", text)
		if w.query == text then
			w.results = if reply and reply.ok then reply.rows else {}
			if term.page == "wiki" then
				api.render(term)
			end
		end
	end)
end

local function searchBox(term, w, body)
	local holder = UI.frame(body, { Position = UDim2.fromOffset(444, 14), Size = UDim2.fromOffset(278, 44), BackgroundColor3 = C.bg })
	UI.stroke(holder, C.line, 2)
	local box = Instance.new("TextBox")
	box.Name = "WikiSearch"
	box.BackgroundTransparency = 1
	box.Position = UDim2.fromOffset(10, 0)
	box.Size = UDim2.new(1, -20, 1, 0)
	box.FontFace = UI.Mono
	box.TextSize = 22
	box.TextColor3 = C.white
	box.PlaceholderColor3 = C.dim
	box.PlaceholderText = "SEARCH..."
	box.TextXAlignment = LEFT
	box.ClearTextOnFocus = false
	box.TextEditable = true
	box.ClipsDescendants = true
	box.Text = w.query or ""
	box.Parent = holder
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > 40 then
			box.Text = string.sub(box.Text, 1, 40)
		end
	end)
	box.FocusLost:Connect(function(enter)
		if enter or box.Text ~= (w.query or "") then
			runSearch(term, w, box.Text)
		end
	end)
end

local function statusTag(parent, status, position, anchor)
	local info = STATUS[status] or STATUS.reported
	return UI.label(parent, info[1], { AnchorPoint = anchor or Vector2.new(1, 0), Position = position, Size = UDim2.fromOffset(130, 26), FontFace = UI.MonoBold, TextSize = 18, TextColor3 = info[2], TextXAlignment = RIGHT })
end

local function drawRow(term, body, row, y, height)
	local card
	local titleColor = C.text
	if row.locked then
		titleColor = C.dim
		card = UI.frame(body, { Position = UDim2.fromOffset(244, y), Size = UDim2.fromOffset(600, height), BackgroundColor3 = C.bg })
		UI.stroke(card, C.faint, 2)
	else
		card = UI.button(body, "", { position = UDim2.fromOffset(244, y), size = UDim2.fromOffset(600, height) }, function()
			openEntry(term, row.id)
		end)
	end
	local small = compact()
	UI.label(card, row.title, { Position = UDim2.fromOffset(14, 4), Size = UDim2.fromOffset(446, 36), FontFace = UI.MonoBold, TextSize = if small then 30 else 25, TextColor3 = titleColor, TextTruncate = Enum.TextTruncate.AtEnd })
	UI.label(card, row.summary or "", { Position = UDim2.fromOffset(14, 40), Size = UDim2.fromOffset(572, 30), TextSize = if small then 25 else 19, TextColor3 = C.dim, TextTruncate = Enum.TextTruncate.AtEnd })
	statusTag(card, row.status, UDim2.new(1, -12, 0, 10))
end

local function install()
	api.pages.wiki = function(term, body)
		local w = stateOf(term)
		local titleX = 24
		if term.kind ~= "archive" then
			UI.button(body, "< BACK", { position = UDim2.fromOffset(20, 12), size = UDim2.fromOffset(110, 48), textSize = 22 }, function()
				api.go(term, "menu")
			end)
			titleX = 142
		end
		UI.label(body, "FACILITY ARCHIVE", { Position = UDim2.fromOffset(titleX, 12), Size = UDim2.fromOffset(300, 48), FontFace = UI.MonoBold, TextSize = 29 })
		searchBox(term, w, body)
		local reduced = player:GetAttribute("LobbyReducedFX") == true
		UI.button(body, if reduced then "FX: LOW" else "FX: FULL", { position = UDim2.fromOffset(730, 14), size = UDim2.fromOffset(114, 44), textSize = 18, textColor = if reduced then C.amber else C.dim }, function()
			player:SetAttribute("LobbyReducedFX", not reduced)
			api.render(term)
		end)
		if not w.index then
			UI.label(body, if w.failed then "ARCHIVE OFFLINE. TRY AGAIN SHORTLY." else "RETRIEVING INDEX ...", { Position = UDim2.fromOffset(24, 220), Size = UDim2.fromOffset(812, 50), FontFace = UI.MonoBold, TextSize = 30, TextXAlignment = CENTER, TextColor3 = if w.failed then C.red else C.text })
			if not w.failed then
				loadIndex(term, w)
			else
				UI.button(body, "RETRY", { position = UDim2.fromOffset(340, 290), size = UDim2.fromOffset(180, 56) }, function()
					w.failed = false
					api.render(term)
				end)
			end
			return
		end
		for i, cat in w.index.categories do
			local selected = not w.results and not w.query and w.category == cat.id
			UI.button(body, cat.name, {
				position = UDim2.fromOffset(16, 70 + (i - 1) * 42),
				size = UDim2.fromOffset(216, 38),
				textSize = if compact() then 24 else 19,
				align = LEFT,
				color = if selected then C.line else C.bg2,
				textColor = if selected then C.white else C.text,
			}, function()
				w.category, w.page, w.query, w.results = cat.id, 1, nil, nil
				api.render(term)
			end)
		end
		local top, perPage = 70, 5
		if w.query then
			UI.label(body, if w.results then (#w.results .. " RESULT" .. (if #w.results == 1 then "" else "S") .. " FOR \"" .. string.upper(w.query) .. "\"") else "SEARCHING ...", { Position = UDim2.fromOffset(248, 68), Size = UDim2.fromOffset(590, 30), TextSize = 21, TextColor3 = C.amber, TextTruncate = Enum.TextTruncate.AtEnd })
			top, perPage = 102, 4
		elseif w.category == "discoveries" then
			UI.label(body, ("FIELD DOCUMENTS RECOVERED: %d   UNSEALED: %d/%d"):format(w.index.found, w.index.unsealed, w.index.unsealed + w.index.sealed), { Position = UDim2.fromOffset(248, 68), Size = UDim2.fromOffset(590, 30), TextSize = 21, TextColor3 = C.amber, TextTruncate = Enum.TextTruncate.AtEnd })
			top, perPage = 102, 4
		end
		local rows = if w.query and not w.results then {} else rowsFor(w)
		local pageCount = math.max(1, math.ceil(#rows / perPage))
		w.page = math.clamp(w.page or 1, 1, pageCount)
		for i = 1, perPage do
			local row = rows[(w.page - 1) * perPage + i]
			if not row then
				break
			end
			drawRow(term, body, row, top + (i - 1) * 82, 76)
		end
		if w.query and w.results and #rows == 0 then
			UI.label(body, "NO MATCHING RECORDS", { Position = UDim2.fromOffset(244, 220), Size = UDim2.fromOffset(600, 44), FontFace = UI.MonoBold, TextSize = 28, TextXAlignment = CENTER, TextColor3 = C.dim })
		end
		if pageCount > 1 then
			UI.button(body, "<", { position = UDim2.fromOffset(380, 490), size = UDim2.fromOffset(70, 46), enabled = w.page > 1 }, function()
				w.page -= 1
				api.render(term)
			end)
			UI.label(body, ("%d/%d"):format(w.page, pageCount), { Position = UDim2.fromOffset(456, 490), Size = UDim2.fromOffset(90, 46), TextSize = 24, TextXAlignment = CENTER })
			UI.button(body, ">", { position = UDim2.fromOffset(552, 490), size = UDim2.fromOffset(70, 46), enabled = w.page < pageCount }, function()
				w.page += 1
				api.render(term)
			end)
		end
	end

	api.pages.wikiEntry = function(term, body, animate)
		local w = stateOf(term)
		local id = term.pageData.id
		local entry = w.cache[id]
		UI.button(body, "< BACK", { position = UDim2.fromOffset(20, 12), size = UDim2.fromOffset(110, 48), textSize = 22 }, function()
			Wiki.back(term)
		end)
		UI.button(body, ">", { position = UDim2.fromOffset(136, 12), size = UDim2.fromOffset(52, 48), textSize = 24, enabled = w.spot < #w.trail }, function()
			forward(term)
		end)
		if not entry then
			UI.label(body, "RETRIEVING RECORD ...", { Position = UDim2.fromOffset(24, 220), Size = UDim2.fromOffset(812, 50), FontFace = UI.MonoBold, TextSize = 30, TextXAlignment = CENTER })
			return
		end
		if not entry.ok then
			UI.label(body, "RECORD SEALED OR UNAVAILABLE", { Position = UDim2.fromOffset(24, 220), Size = UDim2.fromOffset(812, 50), FontFace = UI.MonoBold, TextSize = 30, TextXAlignment = CENTER, TextColor3 = C.red })
			return
		end
		UI.label(body, string.upper(entry.title), { Position = UDim2.fromOffset(200, 12), Size = UDim2.fromOffset(510, 48), FontFace = UI.MonoBold, TextSize = 27, TextTruncate = Enum.TextTruncate.AtEnd })
		statusTag(body, entry.status, UDim2.fromOffset(844, 24))
		UI.frame(body, { Position = UDim2.fromOffset(20, 66), Size = UDim2.fromOffset(824, 2), BackgroundColor3 = C.line })
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = "Article"
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Position = UDim2.fromOffset(24, 76)
		scroll.Size = UDim2.fromOffset(816, 362)
		scroll.CanvasSize = UDim2.new()
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollBarThickness = 10
		scroll.ScrollBarImageColor3 = C.line
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.Parent = body
		local text = UI.label(scroll, entry.text, { Size = UDim2.new(1, -18, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = if compact() then 31 else 24, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		if animate then
			UI.type(text, entry.text, 420)
		end
		local y = 446
		UI.label(body, "SEE ALSO", { Position = UDim2.fromOffset(24, y), Size = UDim2.fromOffset(110, 44), TextSize = 19, TextColor3 = C.dim })
		for i, link in entry.related do
			if i > 3 then
				break
			end
			UI.button(body, link.title, { position = UDim2.fromOffset(130 + (i - 1) * 240, y), size = UDim2.fromOffset(232, 46), textSize = if compact() then 20 else 17, textColor = C.amber }, function()
				openEntry(term, link.id)
			end)
		end
		UI.label(body, "SOURCE: " .. table.concat(entry.sources or {}, "; "), { Visible = not compact(), Position = UDim2.fromOffset(24, 498), Size = UDim2.fromOffset(812, 30), TextSize = 17, TextColor3 = C.faint, TextTruncate = Enum.TextTruncate.AtEnd })
	end
end

function Wiki.install(context)
	api = context
	install()
end

-- A fresh look each time someone sits down, so newly earned records appear.
function Wiki.reset(term)
	if term.wiki then
		term.wiki.index, term.wiki.query, term.wiki.results = nil, nil, nil
		term.wiki.page, term.wiki.spot = 1, 0
		table.clear(term.wiki.trail)
		table.clear(term.wiki.cache)
	end
end

return Wiki
