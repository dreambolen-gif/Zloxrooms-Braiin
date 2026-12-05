-- Level 0 lore and text, shared by the server (what exists where) and clients (what it says).
--   Lore.Entries   collectible notes / documents / photographs / recordings / objects
--   Lore.Files     files on the abandoned terminals (with {CODE}, {MSECTOR}... filled per server)
--   Lore.PA        announcements over speakers that aren't there
--   Lore.Phone     what you hear when you answer the ringing phone
--   Lore.Objectives optional objectives
--   Lore.sector(position) -> "C-07" (the stencils on the walls use the same grid)
--   Lore.fill(text, vars) replaces {KEY} with vars.KEY

local Lore = {}

Lore.Sets = {
	WANDERER = "WANDERER'S NOTES",
	SURVEY = "SURVEY LOGS",
	PHOTO = "PHOTOGRAPHS",
	TAPE = "RECORDINGS",
	OBJECT = "ODDITIES",
}

-- kind: NOTE / DOCUMENT / PHOTO / RECORDING / OBJECT. rare entries only turn up sometimes.
Lore.Entries = {
	w1 = { set = "WANDERER", kind = "NOTE", title = "Day ?", text = "I stopped counting days when the lights stopped changing. They never change. I think that's the point of this place. It wants you to forget there was a before." },
	w2 = { set = "WANDERER", kind = "NOTE", title = "Don't run", text = "It hears you running long before it sees you. Walk. Breathe through your nose. If you hear it growl it's already looking for you, so get a wall between you and it and KEEP WALKING." },
	w3 = { set = "WANDERER", kind = "NOTE", title = "It guesses", text = "It doesn't know where you are. It guesses. Break its line of sight, count to three, then move quietly and it searches the wrong rooms. I've watched it do it from a doorway. It looks around corners like a person would." },
	w4 = { set = "WANDERER", kind = "NOTE", title = "Water", text = "The bottled water tastes like almonds and it makes the buzzing quieter. Drink it before the walls start smiling. Share it. Being alone in here is worse than being thirsty." },
	w5 = { set = "WANDERER", kind = "NOTE", title = "Smiles", text = "If the walls start smiling at you, you've been without water too long. They don't hurt you. They only watch. Don't stare back. They like it when you stare back." },
	w6 = { set = "WANDERER", kind = "NOTE", title = "Not Marcus", text = "Marcus came back from the east halls walking wrong. He didn't blink. He kept saying my name like he was practising it. He only moved when I looked away. That was not Marcus. If someone you know won't stop smiling, RUN." },
	w7 = { set = "WANDERER", kind = "NOTE", title = "Doors", text = "Some doors in here open onto rooms that are bigger than the building. One hallway I walked down three times without turning around. If you find a door that wasn't there yesterday, go in. Just remember the way back." },
	w8 = { set = "WANDERER", kind = "NOTE", title = "Lockers", text = "The grey lockers are safe if it doesn't see you get in. If it sees you get in, it doesn't need to search. I learned that from Dana." },
	w9 = { set = "WANDERER", kind = "NOTE", title = "Tally", text = "IIII IIII IIII IIII II\nI keep marking the walls but every time I come back the count is different. Somebody else is counting with me. Or something is erasing." },
	r1 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 01", text = "LEVEL DESIGNATION: 0\nEnvironment: monochrome yellow office space. Fluorescent fixtures hum at ~60 Hz. Carpet damp throughout. Layout does not repeat at survey scale. All six team members report mild nausea and the sense of being watched from the next room." },
	r2 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 02", text = "ENTITY: 'SCRAP'\nBipedal, approx. 13 ft. Hunts by sight and sound only; no evidence of scent tracking. Observed losing a fleeing subject roughly three seconds after visual contact was broken. It then searched rooms in several directions, pausing to listen. Recommendation: break line of sight, then go quiet." },
	r3 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 03", text = "Fixture failures in this level are not random. Lights near the entity flicker 10-40 seconds before it arrives. Treat a flickering hallway as a warning. Total blackouts occur every few minutes; the entity prowls faster and listens harder in the dark." },
	r4 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 04", text = "DUPLICATE PERSONNEL\nTwo team members encountered copies of colleagues: correct names, correct clothing. Copies approach in silence and stop moving when observed directly. Do NOT allow a duplicate within arm's reach. Confirm identity by voice before approaching anyone." },
	r5 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 05", text = "A maintenance room was located behind a keypad door marked MAINTENANCE. Code is rotated by an unknown party; the current code was recovered from terminal records. Inside: supplies, schematics, a spare tape. Stencilled sector codes on the walls match the schematics." },
	r6 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 06 (final)", text = "We found the exit. It looks like any other door, but cold air comes from the gap underneath and the sign above it buzzes. Everyone who walked through it stopped transmitting. We are going through anyway." },
	r7 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 07: Below", text = "Beneath this level: concrete storage halls with running water and unreliable power (designation: Level 1). Teams that reach it report better morale and fewer 'smiling walls'. The EXIT door is the only confirmed way down. Follow the red arrows." },
	p1 = { set = "PHOTO", kind = "PHOTO", title = "Polaroid: Hallway", text = "A yellow hallway identical to this one. Someone stands at the far end, too far away to make out a face. On the back, in pen: 'it was not there when I took this.'" },
	p2 = { set = "PHOTO", kind = "PHOTO", title = "Polaroid: Group", text = "Five people in hiking gear smiling in front of a fire door. Someone has scratched out four of the faces. The fifth is still smiling. The fifth is looking at the camera from the wrong angle." },
	p3 = { set = "PHOTO", kind = "PHOTO", title = "Polaroid: Pool", rare = true, text = "Bright white tiles, still blue water, no ceiling in sight. On the back: 'level 37? it was quiet there. so quiet. I want to go back.'" },
	p4 = { set = "PHOTO", kind = "PHOTO", title = "Polaroid: You", rare = true, text = "A blurry photo of someone in a yellow hallway with their back turned. Their clothes are exactly like yours. It was taken from very close behind them." },
	c1 = { set = "TAPE", kind = "RECORDING", title = "Cassette, side A", text = "[fluorescent hum]\n...if anyone finds this: it doesn't see well in the dark, but it HEARS. Turn your light off and walk. Don't stop walking. [static] Don't stop—" },
	c2 = { set = "TAPE", kind = "RECORDING", title = "Cassette, side B", text = "[slow breathing]\n...it walked right past my locker. Right past. I could hear it listening. [long pause] It stood there for a minute. Then it went the other way. It was guessing. It doesn't know." },
	c3 = { set = "TAPE", kind = "RECORDING", title = "Answering machine", rare = true, text = "You have... [static] ...one new message.\n[a voice that sounds exactly like yours]\n'Don't trust me.'" },
	o1 = { set = "OBJECT", kind = "OBJECT", title = "Wristwatch", text = "A cheap digital watch. The time is counting backwards. It currently reads -03:12:47 and the battery compartment is empty." },
	o2 = { set = "OBJECT", kind = "OBJECT", title = "Visitor badge", text = "A plastic visitor badge from 'ASYNC HOLDINGS - FLOOR 0'. The name field is blank, but someone has written ME in pencil, very small, over and over." },
	o3 = { set = "OBJECT", kind = "OBJECT", title = "Child's drawing", text = "Crayon on lined paper: a yellow box, a stick figure inside it, a tall black shape behind it. Written across the top in careful letters: MY NEW HOUSE." },
	o4 = { set = "OBJECT", kind = "OBJECT", title = "Brass key", text = "An old brass key on a tag that says ROOM 0. It doesn't fit any door you've seen. It's warm, like someone was just holding it." },
	o5 = { set = "OBJECT", kind = "OBJECT", title = "Compass", rare = true, text = "The needle spins slowly and never settles. When you hold perfectly still, it points behind you." },
}

Lore.Order = { "w1", "w2", "w3", "w4", "w5", "w6", "w7", "w8", "w9", "r1", "r2", "r3", "r4", "r5", "r6", "r7", "p1", "p2", "p3", "p4", "c1", "c2", "c3", "o1", "o2", "o3", "o4", "o5" }

-- Terminal files. kind: doc / chat / log / report / hint / odd.
Lore.Files = {
	{ id = "memo_hum", name = "memo_0412.txt", kind = "doc", text = "TO: Facilities\nRE: the hum\n\nWe have replaced the ballasts on every fixture on this floor. The hum is not coming from the lights. Please stop asking us to replace the ballasts." },
	{ id = "memo_count", name = "headcount.txt", kind = "doc", text = "HEADCOUNT (morning): 14\nHEADCOUNT (noon): 14\nHEADCOUNT (evening): 15\n\nnobody new came in." },
	{ id = "memo_carpet", name = "complaint_carpet.txt", kind = "doc", text = "The carpet is wet again. It is always wet. There are no pipes above this section. There is no floor above this section. There is no above." },
	{ id = "memo_levels", name = "levels_index.txt", kind = "doc", text = "KNOWN LEVELS (unverified)\n 0  - yellow halls (you are here)\n 1  - concrete storage, running water\n 2  - pipes, heat, very narrow\n 3  - electrical station, loud\n 37 - pool rooms, no entities seen\n !  - DO NOT SEARCH FOR THIS ONE\n\nThe exit door from 0 leads to 1. Every time." },
	{ id = "chat_east", name = "chatlog_17.log", kind = "chat", text = "<dana> did you go east\n<marcus> yes\n<dana> what did you find\n<marcus> you\n<dana> what\n<marcus> i found you dana. you were standing in a hallway. you waved.\n<dana> i've been here the whole time\n<marcus> i know" },
	{ id = "chat_run", name = "chatlog_22.log", kind = "chat", text = "<kei> it lost me!!\n<kei> i just walked. didnt run. it went right past the room\n<ash> told you. sprinting is how it finds you\n<kei> my legs are shaking\n<ash> drink some water and stay near the wall" },
	{ id = "chat_name", name = "chatlog_31.log", kind = "chat", text = "<ash> who keeps logging in as me\n<ash> i'm serious. there's two of me in the user list\n<ash> one of them is typing right now\n<ash> it isn't me" },
	{ id = "log_corrupt", name = "sys_####.log", kind = "log", text = "[00:00:00] boot OK\n[00:00:01] sensors OK\n[00:00:01] occupants: 1\n[03:12:47] occupants: 2\n[03:12:47] occupants: 2\n[03:12:4#] occ#pants: ##\n[??:??:??] it is in the room with the terminal" },
	{ id = "log_lights", name = "lighting_ctrl.log", kind = "log", text = "ZONE 4 FAULT\nZONE 4 FAULT\nZONE 5 FAULT\nZONE 6 FAULT\n> zones failing in sequence. direction: TOWARD TERMINAL\n> estimated arrival: soon" },
	{ id = "rep_incident", name = "incident_2291.rpt", kind = "report", text = "INCIDENT REPORT 2291\nStaff member walked into a wall in sector {RSECTOR} and did not come out the other side. Witnesses describe a door 'that was there for a second'. Search of the wall found wallpaper and nothing else." },
	{ id = "rep_mimic", name = "incident_2304.rpt", kind = "report", text = "INCIDENT REPORT 2304\nA second copy of a team member followed the group for 20 minutes at a distance of roughly 40 feet. It stopped whenever someone turned around. When the real member called its name, it smiled. Too wide." },
	{ id = "rep_smile", name = "incident_2310.rpt", kind = "report", text = "INCIDENT REPORT 2310\nSubject reported faces 'smiling out of the wallpaper' after an extended period without almond water. Faces did not move. Subject would not stop apologising to them." },
	{ id = "hint_code", name = "maintenance_access.txt", kind = "hint", text = "MAINTENANCE ACCESS\nPanel location: sector {MSECTOR}\nCurrent code: {CODE}\n\nDo not write this down. (Someone always writes it down.)" },
	{ id = "hint_room", name = "survey_anomaly.txt", kind = "hint", text = "ANOMALY NOTE\nA door in sector {RSECTOR} opens onto a space that cannot fit behind it. Surveyors who went in describe it differently each time. Bring water." },
	{ id = "hint_camp", name = "supplies.txt", kind = "hint", text = "SUPPLY CACHE\nSomebody set up camp around sector {CAMPSECTOR}. Mattress, water, a lantern. They left in a hurry. They left their notes." },
	{ id = "hint_exit", name = "exit_route.txt", kind = "hint", text = "EXIT\nThe exit door is in sector {XSECTOR}. Red EXIT arrows are painted along the last stretch. Listen for the door: it creaks and knocks every minute or so." },
	{ id = "odd_watch", name = "camera_feed_03.mov", kind = "odd", rare = true, text = "[PLAYBACK]\nA fixed camera view of a yellow room. A desk. A terminal. Someone sitting at the terminal, reading.\n\nThe someone is wearing your clothes.\n\nThe timestamp is now." },
	{ id = "odd_hello", name = "hello.txt", kind = "odd", rare = true, text = "hello {PLAYER}\n\nyou've been here {MINUTES} minutes\n\nwe've been here longer" },
}

Lore.PA = {
	"ATTENTION. THIS IS A REMINDER THAT LEVEL 0 HAS NO EXITS. PLEASE REMAIN CALM.",
	"WOULD THE OCCUPANT OF HALLWAY [static] PLEASE STOP RUNNING. IT CAN HEAR YOU.",
	"MAINTENANCE WILL BE PERFORMED ON THE LIGHTING SYSTEM. EXPECT DARKNESS.",
	"THE TIME IS {TIME}. THE TIME IS {TIME}. THE TIME IS-",
	"ATTENTION {PLAYER}. SOMEONE IS LOOKING FOR YOU.",
	"THANK YOU FOR YOUR PATIENCE. YOU HAVE BEEN HERE FOR {MINUTES} MINUTES.",
	"[static] ...DO NOT TRUST ANYONE WHO DOES NOT BLINK... [static]",
	"REMINDER: ALMOND WATER IS COMPLIMENTARY. PLEASE STAY HYDRATED.",
	"THE MAINTENANCE ROOM IS LOCATED IN SECTOR {MSECTOR}. AUTHORISED PERSONNEL ONLY.",
	"ALL STAFF PLEASE RETURN TO YOUR DESKS. ALL STAFF. ALL STAFF. ALL S-",
}

Lore.Phone = {
	"[heavy breathing]\n...it's standing behind the door you just walked past.",
	"Hello? Hello?! Can you hear me? Don't go toward the flickering lights, don't-\n[click]",
	"[a voice exactly like yours]\n'Don't trust me.'",
	"This is a recording. The maintenance code is {CODE}. This is a recording. This is a",
	"[static, then someone humming a lullaby very slowly]",
	"We can hear you walking. Keep walking. Don't run.",
}

Lore.Objectives = {
	terminal = "READ AN ABANDONED TERMINAL",
	documents = "RECOVER 3 DOCUMENTS",
	maintenance = "GET INTO THE MAINTENANCE ROOM",
	anomaly = "FIND A ROOM THAT SHOULDN'T EXIST",
	phone = "ANSWER THE RINGING PHONE",
	blackout = "SURVIVE A BLACKOUT",
	escape = "LOSE THE ENTITY IN A CHASE",
	together = "STAY TOGETHER FOR 30 SECONDS",
	water = "DRINK ALMOND WATER",
}

-- The sector grid painted on the walls.
local LETTERS = "ABCDEFGHIJKLMNOP"
local ORIGIN_X, ORIGIN_Z, CELL = -40, -400, 110
function Lore.sector(position)
	local col = math.clamp(math.floor((position.X - ORIGIN_X) / CELL) + 1, 1, #LETTERS)
	local row = math.max(1, math.floor((position.Z - ORIGIN_Z) / CELL) + 1)
	return string.sub(LETTERS, col, col) .. "-" .. string.format("%02d", row)
end

function Lore.fill(text, vars)
	return (string.gsub(text, "{(%u+)}", function(key)
		local v = vars and vars[key]
		return if v ~= nil then tostring(v) else "{" .. key .. "}"
	end))
end

return Lore
