--!strict
-- Room registry: every concept in the Free Run Level Catalog, Room Concepts Set 2 and the rendered images.
-- readiness: "ready" = has a builder and may spawn; "planned" = designed, no verified build yet (never spawns);
-- "reference" = tentative catalog entry kept for reference only (never spawns).
-- role: district (whole footprint preset), interior (fills one block, span 1) or macro (fills a 2x2 block macro),
-- station (rally/relay furniture), annex (rare optional discovery).
-- group: common / altered / rare (Plan: ~75 / 20 / 5 by count).
-- sockets: sides a room may open onto halls (W/E/S/N). Builders choose a seeded subset with at least one.
export type Entry = {
	id: string, name: string, ref: string, image: string?, role: string, group: string, themes: { string },
	span: number, sockets: { string }, weight: number, anchors: { string }, readiness: string,
	footprintMeters: { number }?, aliasOf: string?,
}

local ALL = { "W", "E", "S", "N" }
local R: { Entry } = {}
local function add(e: any) table.insert(R, e :: Entry) end

-- District presets (footprints from Free Run District Scale / free-run-layout.js scaleProfiles).
add({ id = "district.office_campus", name = "Office Campus", ref = "District Scale: Office Campus", role = "district", group = "common", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay", "annex" }, readiness = "ready", footprintMeters = { 1150, 860 } })
add({ id = "district.switchback_offices", name = "Switchback Offices", ref = "free-run-layout.js office", role = "district", group = "common", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 920, 800 } })
add({ id = "district.fog_exchange", name = "Fog Exchange", ref = "free-run-layout.js office", role = "district", group = "common", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 1350, 1000 } })
add({ id = "district.endless_office_floor", name = "Endless Office Floor", ref = "District Scale: Endless Office Floor", image = "Free Run District Overview.png", role = "district", group = "common", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay", "annex" }, readiness = "ready", footprintMeters = { 2392, 2832 } })
add({ id = "district.flooded_office_campus", name = "Flooded Office Campus", ref = "free-run-layout.js altered", role = "district", group = "altered", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 1050, 950 } })
add({ id = "district.split_light_offices", name = "Split-Light Offices", ref = "free-run-layout.js altered", role = "district", group = "altered", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 900, 750 } })
add({ id = "district.walnut_copy_complex", name = "Walnut Copy Complex", ref = "free-run-layout.js altered; Level 5", role = "district", group = "altered", themes = { "office" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 1250, 900 } })
add({ id = "district.directory_mall", name = "Directory Mall", ref = "District Scale: Directory Mall", image = "Free Run District Overview.png", role = "district", group = "rare", themes = { "mall" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay", "annex" }, readiness = "ready", footprintMeters = { 1900, 1500 } })
add({ id = "district.school_campus", name = "School Campus", ref = "District Scale: School Campus (JCCC area reference)", image = "Free Run District Overview.png", role = "district", group = "rare", themes = { "school" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay", "annex" }, readiness = "ready", footprintMeters = { 1100, 900 } })
add({ id = "district.tile_reservoir", name = "Tile Reservoir", ref = "Level 37 / The Poolrooms", image = "Free Run District Overview.png", role = "district", group = "rare", themes = { "reservoir" }, span = 0, sockets = ALL, weight = 1, anchors = { "station", "relay" }, readiness = "ready", footprintMeters = { 1600, 1200 } })
add({ id = "district.relay_concourse", name = "Relay Concourse", ref = "The Hub", role = "district", group = "common", themes = { "relay" }, span = 0, sockets = ALL, weight = 1, anchors = { "station" }, readiness = "ready", footprintMeters = { 340, 180 } })
add({ id = "district.transition_wing", name = "Transition Wing", ref = "District Scale: Transition Wing", role = "district", group = "common", themes = { "seam" }, span = 0, sockets = ALL, weight = 1, anchors = { "station" }, readiness = "ready", footprintMeters = { 500, 280 } })

-- Playable interior subset (first build).
add({ id = "switchback_office", name = "Switchback Office", ref = "Level 0 -> Yellow Office Kit", image = "Switchback Office.png", role = "interior", group = "common", themes = { "office", "seam" }, span = 1, sockets = ALL, weight = 4, anchors = { "clue", "relay_hook" }, readiness = "ready" })
add({ id = "open_office", name = "Vacancy Floor", ref = "Level 4 / Abandoned Office", role = "interior", group = "common", themes = { "office", "seam" }, span = 1, sockets = ALL, weight = 5, anchors = { "clue" }, readiness = "ready" })
add({ id = "blind_reception", name = "Blind Reception", ref = "Level 0 (Set 2)", image = "Blind Reception.png", role = "interior", group = "common", themes = { "office", "seam" }, span = 1, sockets = { "W", "E", "S" }, weight = 2, anchors = { "clue" }, readiness = "ready" })
add({ id = "split_light_corridor", name = "Split-Light Corridor", ref = "Level 0 (Set 2)", image = "Split-Light Corridor.png", role = "interior", group = "common", themes = { "office", "seam" }, span = 1, sockets = ALL, weight = 2, anchors = { "clue" }, readiness = "ready" })
add({ id = "closed_block", name = "Closed Block", ref = "filler (walls only)", role = "interior", group = "common", themes = { "office", "mall", "school", "reservoir", "seam", "relay" }, span = 1, sockets = {}, weight = 2, anchors = {}, readiness = "ready" })
add({ id = "fog_exchange", name = "Fog Exchange", ref = "Level 0 (Set 2)", image = "Fog Exchange.png", role = "macro", group = "altered", themes = { "office" }, span = 2, sockets = ALL, weight = 1, anchors = { "clue", "event" }, readiness = "ready" })
add({ id = "walnut_copy_wing", name = "Walnut Copy Wing", ref = "Level 5 / Terror Hotel", image = "Walnut Copy Wing.png", role = "interior", group = "altered", themes = { "office" }, span = 1, sockets = { "W", "E" }, weight = 2, anchors = { "clue", "task" }, readiness = "ready" })
add({ id = "emergency_office", name = "Emergency Office", ref = "Level 0.1", role = "interior", group = "altered", themes = { "office" }, span = 1, sockets = ALL, weight = 1, anchors = { "event" }, readiness = "ready" })
add({ id = "unclaimed_parcel_hall", name = "Unclaimed Parcel Hall", ref = "The End", image = "Unclaimed Parcel Hall.png", role = "interior", group = "altered", themes = { "mall", "office" }, span = 1, sockets = { "W", "E", "S" }, weight = 1, anchors = { "task" }, readiness = "ready" })
add({ id = "mall_shop_row", name = "Shuttered Shop Row", ref = "Directory Mall concourse", role = "interior", group = "common", themes = { "mall" }, span = 1, sockets = ALL, weight = 5, anchors = { "clue" }, readiness = "ready" })
add({ id = "directory_atrium", name = "Directory Atrium", ref = "Directory Mall landmark", image = "Directory Atrium.png", role = "macro", group = "altered", themes = { "mall" }, span = 2, sockets = ALL, weight = 2, anchors = { "station", "landmark" }, readiness = "ready" })
add({ id = "food_court", name = "Food Court", ref = "Directory Mall", role = "macro", group = "common", themes = { "mall" }, span = 2, sockets = ALL, weight = 1, anchors = { "landmark" }, readiness = "ready" })
add({ id = "classroom_wing", name = "School Wing", ref = "Level 52", role = "interior", group = "common", themes = { "school" }, span = 1, sockets = ALL, weight = 5, anchors = { "clue" }, readiness = "ready" })
add({ id = "school_courtyard", name = "Courtyard", ref = "School Campus courtyards", role = "macro", group = "altered", themes = { "school" }, span = 2, sockets = ALL, weight = 1, anchors = { "landmark" }, readiness = "ready" })
add({ id = "tile_reservoir", name = "Tile Reservoir", ref = "Level 37 / The Poolrooms", image = "Tile Reservoir.png", role = "interior", group = "common", themes = { "reservoir" }, span = 1, sockets = ALL, weight = 4, anchors = { "clue", "task" }, readiness = "ready" })
add({ id = "reservoir_basin", name = "Reservoir Basin", ref = "Level 37.2 / Dark Poolrooms (bridge + dry bypass)", role = "macro", group = "altered", themes = { "reservoir" }, span = 2, sockets = ALL, weight = 1, anchors = { "landmark" }, readiness = "ready" })
add({ id = "condensate_gallery", name = "Condensate Gallery", ref = "Boiler Room", image = "Condensate Gallery.png", role = "interior", group = "altered", themes = { "reservoir", "relay" }, span = 1, sockets = { "W", "E" }, weight = 2, anchors = { "clue" }, readiness = "ready" })
add({ id = "relay_concourse_hall", name = "Relay Concourse Hall", ref = "The Hub", role = "interior", group = "common", themes = { "relay" }, span = 1, sockets = ALL, weight = 3, anchors = { "station" }, readiness = "ready" })
add({ id = "break_nook", name = "Break Nook (rally station)", ref = "The Snackrooms", role = "station", group = "common", themes = { "office", "mall", "school", "reservoir", "relay", "seam" }, span = 1, sockets = ALL, weight = 0, anchors = { "station" }, readiness = "ready" })
add({ id = "relay_room", name = "Relay Room (Trace the Relay)", ref = "Level 3 / Electrical Station -> Circuit Gallery", role = "station", group = "common", themes = { "office", "mall", "school", "reservoir" }, span = 1, sockets = { "S", "W", "E" }, weight = 0, anchors = { "task" }, readiness = "ready" })
add({ id = "lantern_party_annex", name = "Lantern Party Annex", ref = "Level Fun", image = "Lantern Party Annex.png", role = "annex", group = "rare", themes = { "office", "mall", "school", "seam" }, span = 1, sockets = { "W", "S" }, weight = 2, anchors = { "discovery" }, readiness = "ready" })
add({ id = "skylight_court", name = "Skylight Court", ref = "Level 0 secret room (Blender kit)", role = "annex", group = "rare", themes = { "office", "seam" }, span = 1, sockets = { "W", "S" }, weight = 1, anchors = { "discovery" }, readiness = "ready" })
add({ id = "misfiled_room", name = "Misfiled Room", ref = "Level You Cheated", role = "annex", group = "rare", themes = { "office", "reservoir", "seam" }, span = 1, sockets = { "W", "S" }, weight = 1, anchors = { "discovery" }, readiness = "ready" })

-- Content backlog (planned: designed, no verified build; cannot spawn).
local function planned(id: string, name: string, ref: string, image: string?, group: string?)
	add({ id = id, name = name, ref = ref, image = image, role = "interior", group = group or "altered", themes = { "office" }, span = 1, sockets = ALL, weight = 1, anchors = {}, readiness = "planned" })
end
planned("loading_apron", "Loading Apron", "Level 1 / Habitable Zone")
planned("return_air_ducts", "Return Air Ducts", "Level 2 / Pipe Dreams")
planned("circuit_gallery", "Circuit Gallery", "Level 3 / Electrical Station")
planned("shutter_sprint", "Shutter Sprint", "Level ! / Run For Your Life!")
planned("model_village_green", "Model Village Green", "Level 94", "Model Village Green.png", "rare")
planned("black_lamp_passage", "Black Lamp Passage", "Level 6 / Lights Out")
planned("sunken_loading_dock", "Sunken Loading Dock", "Level 7 / Thalassophobia")
planned("chalk_undercroft", "Chalk Undercroft", "Level 8 / Cave System")
planned("interior_window_bay", "Interior Window Bay", "Level 0.11")
planned("cul_de_sac_set", "Cul-de-sac Set", "Level 9 / Darkened Suburbs", nil, "rare")
planned("field_verge", "Field Verge", "Level 10", nil, "rare")
planned("terminal_arcade", "Terminal Arcade", "Level 3999", nil, "rare")
planned("closed_fit_out", "Closed Fit-Out", "Level 0.2")
planned("runners_landing", "Runner's Landing", "Level !~! / Hotel Chase")
planned("mezzanine_well", "Mezzanine Well", "Level 188", "Mezzanine Well.png", "rare")
planned("submerged_canopy", "Submerged Canopy", "Level 37.2 / Dark Poolrooms")
planned("closed_play_loft", "Closed Play Loft", "Level Fun+")
planned("facility_basin", "Facility Basin", "Level 55.1")
planned("retired_aquarium_lobby", "Retired Aquarium Lobby", "Level 421 / Plastic Mariana", nil, "rare")
planned("rooted_service_bay", "Rooted Service Bay", "Overgrowth")
planned("stairlight_core", "Stairlight Core", "Level 9223372036854775807", nil, "rare")
planned("after_hours_sitting_room", "After-hours Sitting Room", "Level 974")
planned("covered_meadow", "Covered Meadow", "The Grassrooms", nil, "rare")
planned("stockroom_shelter", "Stockroom Shelter", "The Bunker")
planned("empty_stage_annex", "Empty Stage Annex", "Animated Kingdom")
planned("retired_waystation", "Retired Waystation", "Abandoned Outpost")
planned("paper_intake", "Paper Intake", "The Manilla Room")
planned("frosted_annex", "Frosted Annex", "Level 0.3")
planned("survey_depot", "Survey Depot", "The M.E.G. Base")
planned("joke_oddity", "Tiny Duplicate Door", "Joke entries", nil, "rare")

-- Tentative index entries: reference only until their design is decided.
local function reference(id: string, name: string, ref: string)
	add({ id = id, name = name, ref = ref, role = "interior", group = "rare", themes = {}, span = 1, sockets = {}, weight = 0, anchors = {}, readiness = "reference" })
end
reference("arcade_service_closet", "Arcade Service Closet", "Level 25 (tentative)")
reference("snowlit_verge", "Snowlit Verge", "partly covered winter entry (label unverified)")
reference("cleanup_hall", "Cleanup Hall", "The Afterparty (optional experiment)")
reference("unlit_annex", "Unlit Annex", "Unknown Dark Level (optional experiment)")
reference("service_street_view", "Service Street View", "Level 11 (look-out only)")

-- Aliases: catalog names that resolve to an existing entry.
local ALIASES: { [string]: string } = {
	["Yellow Office Kit"] = "switchback_office",
	["Vacancy Floor"] = "open_office",
	["School Wing"] = "classroom_wing",
	["Relay Concourse"] = "district.relay_concourse",
	["Break Nook"] = "break_nook",
	["Emergency Office"] = "emergency_office",
	["Misfiled Room"] = "misfiled_room",
}

local Registry = { entries = R, aliases = ALIASES, byId = {} :: { [string]: Entry } }
for _, e in ipairs(R) do Registry.byId[e.id] = e end

-- Every rendered room image (12) plus the overview. Tests check each maps to an entry.
Registry.IMAGES = {
	"Blind Reception.png", "Condensate Gallery.png", "Directory Atrium.png", "Fog Exchange.png",
	"Lantern Party Annex.png", "Mezzanine Well.png", "Model Village Green.png", "Split-Light Corridor.png",
	"Switchback Office.png", "Tile Reservoir.png", "Unclaimed Parcel Hall.png", "Walnut Copy Wing.png",
	"Free Run District Overview.png",
}

-- Spawnable entries for a theme and role (ready only).
function Registry.pool(theme: string, role: string, group: string?): { Entry }
	local out = {}
	for _, e in ipairs(R) do
		if e.readiness == "ready" and e.role == role and (group == nil or e.group == group) and table.find(e.themes, theme) then
			table.insert(out, e)
		end
	end
	return out
end

-- Returns a list of problems (empty = valid).
function Registry.validate(): { string }
	local problems, seen = {}, {}
	for _, e in ipairs(R) do
		if seen[e.id] then table.insert(problems, "duplicate id " .. e.id) end
		seen[e.id] = true
		for _, s in ipairs(e.sockets) do
			if not table.find(ALL, s) then table.insert(problems, e.id .. " invalid socket " .. s) end
		end
		if e.readiness == "ready" and (e.role == "interior" or e.role == "macro" or e.role == "annex") and e.id ~= "closed_block" and #e.sockets == 0 then
			table.insert(problems, e.id .. " ready room without sockets")
		end
		if not ({ ready = 1, planned = 1, reference = 1 } :: any)[e.readiness] then table.insert(problems, e.id .. " bad readiness") end
		if not ({ common = 1, altered = 1, rare = 1 } :: any)[e.group] then table.insert(problems, e.id .. " bad group") end
	end
	for name, target in pairs(ALIASES) do
		if not seen[target] then table.insert(problems, "alias " .. name .. " -> missing " .. target) end
	end
	for _, img in ipairs(Registry.IMAGES) do
		local found = false
		for _, e in ipairs(R) do if e.image == img then found = true end end
		if not found then table.insert(problems, "unmapped image " .. img) end
	end
	return problems
end

return Registry
