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
	RECORDS = "RECORDS OFFICE",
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
	r7 = { set = "SURVEY", kind = "DOCUMENT", title = "Survey Log 07: Below", text = "Beneath this level: concrete storage halls with running water and unreliable power (designation: Level 1). Teams that reach it report better morale and fewer 'smiling walls'. Three doors on this floor are marked EXIT. One goes down. Knock first." },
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
	-- filed in the Records office, and only there
	x1 = { set = "RECORDS", kind = "DOCUMENT", roomOnly = true, title = "Work Order 0417", text = "WORK ORDER 0417\nFixture replaced, sector unknown. Reporter states the ceiling 'was further away last week'. Ceiling measured at regulation height. Reporter has been told this four times.\n\nSTATUS: closed. Reopened. Closed." },
	x2 = { set = "RECORDS", kind = "DOCUMENT", roomOnly = true, title = "Floor Plan, Revision 9", text = "REVISION 9 differs from Revision 8 by eleven corridors. No construction took place between revisions. Two surveyors were sent to reconcile the plans. Both reported that both plans were correct, and neither surveyor has filed anything since." },
	x3 = { set = "RECORDS", kind = "DOCUMENT", roomOnly = true, title = "Staff Transfer Slip", text = "STAFF TRANSFER\nFrom: Level 0\nTo: Level 1 (storage, lower)\nReason given: 'found the right door'\n\nThe personnel file does not show that this employee arrived. It does show that this employee left." },
	x4 = { set = "RECORDS", kind = "NOTE", roomOnly = true, title = "Note on the Break Room Table", text = "Whoever keeps turning the chairs: we can see you doing it. We can see you doing it when nobody is in here. Please stop.\n\n- second shift" },
	x5 = { set = "RECORDS", kind = "DOCUMENT", roomOnly = true, title = "Minutes of the Last Meeting", text = "PRESENT: 9\nAPOLOGIES: 0\n\n1. Headcount taken. It came to 10.\n2. Headcount taken again.\n3. Meeting adjourned until someone can explain the chair at the end of the table." },
	x6 = { set = "RECORDS", kind = "NOTE", roomOnly = true, title = "Folded Inside a Locker", text = "If you're reading this you were looking for somewhere to hide. Good instinct. It only checks a locker if it saw you get in. Stay quiet until the footsteps go." },
	x7 = { set = "RECORDS", kind = "DOCUMENT", roomOnly = true, title = "Janitor's Log", text = "Mopped the hall outside the copy room. Mopped it again. The wet footprints go in and don't come out. Mopped them anyway.\n\nThis closet was not on my round yesterday." },
}

Lore.Order = { "w1", "w2", "w3", "w4", "w5", "w6", "w7", "w8", "w9", "r1", "r2", "r3", "r4", "r5", "r6", "r7", "p1", "p2", "p3", "p4", "c1", "c2", "c3", "o1", "o2", "o3", "o4", "o5", "x1", "x2", "x3", "x4", "x5", "x6", "x7" }

-- Terminal files. kind: doc / chat / log / report / hint / odd.
Lore.Files = {
	{ id = "incident_silent", name = "power_gap_0314.rpt", kind = "report", text = "FACILITIES RECORD 03:14\nTwo minutes without the hum. The wall clocks were the only fixtures still lit. The tape has no sound except shoes on carpet. Counted fourteen pairs of shoes and fifteen sets of steps." },
	{ id = "memo_survey", name = "route_survey_index.txt", kind = "doc", text = "SECURITY / ROUTE SURVEYS\nOne copy in the camera office drawers. Spare sheets travel with the filing cabinets. Some terminals cached the map. For this survey the maintenance room is in {MSECTOR}. A green mark means the exit passed the knock test." },
	{ id = "memo_smiler", name = "beam_test_03.log", kind = "log", text = "BEAM TEST\nFace A vanished as soon as it saw the beam. Face B put the lamp out. Face C just waited at the far end. The lights came back when the operator stopped looking down the hall." },
	{ id = "chat_corridor_b1", name = "corridor_b1_chat.log", kind = "chat", text = "<kei> corridor B-1 only goes dark one bend at a time\n<dana> stop calling it a corridor. we passed the same door four times\n<kei> third time it had a face behind it" },
	{ id = "rep_court", name = "transfer_record_07.rpt", kind = "report", text = "TRANSFER RECORD 07\nTwo workers fell through carpet in different sectors. One reported a lit skylight and a tree. The other described an empty office and a single blue chair. Both came back through an ordinary door." },
	{ id = "memo_hum", name = "memo_0412.txt", kind = "doc", text = "TO: Facilities\nRE: the hum\n\nWe have replaced the ballasts on every fixture on this floor. The hum is not coming from the lights. Please stop asking us to replace the ballasts." },
	{ id = "memo_count", name = "headcount.txt", kind = "doc", text = "HEADCOUNT (morning): 14\nHEADCOUNT (noon): 14\nHEADCOUNT (evening): 15\n\nnobody new came in." },
	{ id = "memo_carpet", name = "complaint_carpet.txt", kind = "doc", text = "The carpet is wet again. It is always wet. There are no pipes above this section. There is no floor above this section. There is no above." },
	{ id = "memo_levels", name = "levels_index.txt", kind = "doc", text = "KNOWN LEVELS (unverified)\n 0  - yellow halls (you are here)\n 1  - concrete storage, running water\n 2  - pipes, heat, very narrow\n 3  - electrical station, loud\n 37 - pool rooms, no entities seen\n !  - DO NOT SEARCH FOR THIS ONE\n\nThe right door from 0 leads to 1. Every time. Ask it first." },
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
	{ id = "hint_exit", name = "exit_route.txt", kind = "hint", text = "EXIT CONTROL\nRelease network: ACTIVE\nDoors marked EXIT: sectors {XDOORS}. Only one is authorised.\nINSPECTION: the release in sector {XFAULT} is wired to nothing.\n\nAn authorised door answers a knock: the same number back, evenly spaced. Anything else, walk away.\nThe release is the box on the wall beside the door. It runs for 30 seconds and everything on this floor will hear it." },
	{ id = "odd_watch", name = "camera_feed_03.mov", kind = "odd", rare = true, text = "[PLAYBACK]\nA fixed camera view of a yellow room. A desk. A terminal. Someone sitting at the terminal, reading.\n\nThe someone is wearing your clothes.\n\nThe timestamp is now." },
	{ id = "odd_hello", name = "hello.txt", kind = "odd", rare = true, text = "hello {PLAYER}\n\nyou've been here {MINUTES} minutes\n\nwe've been here longer" },
}

-- What exit_route.txt says while the exit circuit has no power (Interactables swaps it in).
Lore.ExitOffline = "EXIT CONTROL\nRelease network: OFFLINE\nNo power on the exit circuit. Every exit door is dead until the main breaker is thrown.\n\nMain breaker: MAINTENANCE, sector {MSECTOR}."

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

-- PA lines tied to the power. Atmosphere only; never codes, exits or directions.
Lore.PowerNotices = {
	"NOTICE. THE POWER WILL BE INTERRUPTED. THIS IS NOT A FAULT.",
	"LOAD SHEDDING IS SCHEDULED. THE DARK IS PART OF THE PROCESS.",
	"PLEASE REMAIN WHERE YOU ARE. THE LIGHTS HAVE BEEN INFORMED.",
	"A BRIEF OUTAGE IS APPROACHING. WE REGRET NOTHING.",
	"THE BUILDING WILL REST SHORTLY. PLEASE DO NOT WAKE IT.",
}

Lore.PowerBack = {
	"[static] ...POWER RESTORED. PLEASE DISREGARD WHAT YOU HEARD IN THE DARK.",
	"SERVICE HAS RESUMED. [static] HEADCOUNT IS NOW... DIFFERENT.",
	"THANK YOU FOR YOUR PATIENCE. SOMETHING MOVED WHILE YOU WAITED.",
	"[crackle] LIGHTS RESTORED. PLEASE CONFIRM THAT YOU ARE STILL YOU.",
	"POWER IS BACK. THE SILENCE WAS SCHEDULED. THE OTHER SOUNDS WERE NOT.",
}

Lore.LowSanityPA = {
	"THE ROOM NEXT TO YOURS IS EMPTY. IT HAS BEEN EMPTY. IT IS SAYING YOUR NAME.",
	"THE ROOM BEHIND THE WALL YOU ARE FACING HAS A WINDOW. THERE ARE NO WINDOWS.",
	"THE ROOM ABOVE YOU IS VERY QUIET. IT IS LISTENING TO THE ONE BELOW.",
	"ADJACENT ROOM: OCCUPIED. ADJACENT ROOM: OCCUPIED BY YOU. PLEASE RETURN.",
	"THE NEAREST ROOM HAS BEEN MOVED. PLEASE DO NOT LOOK FOR WHERE.",
}

Lore.Phone = {
	"[heavy breathing]\n...it's standing behind the door you just walked past.",
	"Hello? Hello?! Can you hear me? Don't go toward the flickering lights, don't-\n[click]",
	"[a voice exactly like yours]\n'Don't trust me.'",
	"This is a recording. The maintenance code is {CODE}. This is a recording. This is a",
	"[static, then someone humming a lullaby very slowly]",
	"We can hear you walking. Keep walking. Don't run.",
	"Facilities. Once the power's back, knock before you touch a release. The good door gives your knocks back. Same number. Even. If it stumbles or says nothing, leave it alone.",
}

-- Pages from the copier (ServiceRooms). A "wrong" page shows a familiar room with one thing out
-- of place. None of these ever state a door code or an exit: those only come from live values.
Lore.Copies = {
	forms = {
		{ title = "Form 11-B: Request for Chair", text = "REQUEST FOR CHAIR\nChairs requested: 1\nChairs present: 4\nReason for request: ________\n\nPlease do not request chairs for people who have left." },
		{ title = "Timesheet", text = "WEEK ENDING: ________\nMon  09:00 - 17:00\nTue  09:00 - 17:00\nWed  09:00 - 17:00\nThu  09:00 - 09:00\nFri  09:00\n\nManager's signature: ________" },
		{ title = "Supply Order", text = "SUPPLY ORDER\n12 x fluorescent tube (warm)\n40 x carpet tile\n1 x carpet, replacement\n1 x carpet, replacement\n1 x carpet, replacement\n\nNOTE: please stop ordering carpet." },
		{ title = "Visitor Sign-In", text = "NAME          IN      OUT\nD. West       09:02   17:00\nM. Okafor     09:05   17:01\nK. Lindh      09:11\nA. Voss       09:11\n{PLAYER}      now" },
	},
	lore = {
		{ title = "Facilities Memo 88", text = "This floor has been surveyed eleven times and has produced eleven floor plans. All of them are accurate. Please do not ask Facilities which one to use." },
		{ title = "Incident Summary", text = "Two members of staff entered the same office from different corridors at the same time. Neither saw the other. Both describe the room in identical detail, including the person sitting in it." },
		{ title = "Note Clipped to a Form", text = "If you find the right door there are concrete stairs behind it. Nobody who took them has come back up. We have been told this is a good sign." },
		{ title = "Memo: The Hum", text = "The hum is the sound of the building being occupied. If the hum stops in a corridor, nothing is wrong with the corridor. Keep walking." },
	},
	wrong = {
		{ title = "Photocopy: Break Room", text = "A grainy copy of the break room. A table, the vending machine, four chairs. All four chairs are facing the same wall. There is nothing on that wall." },
		{ title = "Photocopy: This Room", text = "A copy of this room, taken from the doorway. The lid of the copier is up. Someone is standing at it with their back to the camera. They are wearing your clothes." },
		{ title = "Photocopy: Corridor", text = "A yellow corridor you are sure you walked down. In the copy there is a door on the left. You don't remember a door on the left." },
	},
}

-- The screens on the workstation carts (Vignettes). They never say anything you need.
Lore.CartLogs = {
	"MOBILE WORKSTATION 2\nNot to be moved without a signature.\n\nThere are eleven signatures on the form. None of them match. All of them are dated today.",
	"MOBILE WORKSTATION 5\nINVENTORY CHECK\ncart present\ncart present\ncart was not here yesterday\ncart present",
	"MOBILE WORKSTATION 7\nTo whoever keeps wheeling this around: the corridor it was in doesn't go where it used to. Please leave it where it is.",
}

-- Cards at the PA desk. The stale ones say when they were written, so nobody takes them for news.
Lore.Broadcast = {
	"[CARD DATED 1996] THE THIRD FLOOR IS CLOSED FOR CARPET. THERE IS NO THIRD FLOOR.",
	"[CARD DATED 2003] WOULD WHOEVER IS IN THE BREAK ROOM PLEASE STOP MOVING THE CHAIRS.",
	"[CARD DATED 2009] STAFF ARE REMINDED THAT THE HUM IS NORMAL.",
	"[CARD DATED 2014] THE EVACUATION ROUTE HAS BEEN UPDATED. THE EVACUATION ROUTE HAS BEEN UPDATED AGAIN.",
	"[UNDATED CARD] IF YOU CAN HEAR THIS, YOU ARE STILL ON THE FLOOR.",
}

-- Now and then the phone knows which room you just walked out of (Interactables).
Lore.PhoneEcho = {
	"Facilities. Somebody just left {ROOM}. You left the light on. We turned it off for you.",
	"[a recording of footsteps, then a door]\n...that was you, leaving {ROOM}. Wasn't it.",
	"Please return the chair in {ROOM} to its original location.",
	"You didn't look behind the desk in {ROOM}. That's all right. It looked at you.",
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
