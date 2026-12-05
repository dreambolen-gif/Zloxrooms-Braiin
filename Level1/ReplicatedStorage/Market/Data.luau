-- Level 1 market content, shared by MarketDirector (server) and MarketClient: the documents you can
-- read, receipts, what's in the freezers, odd products, the store announcements, and the table of
-- rare market events (who sees them, how rare, how long, in which parts of the story).
-- Event phases: a phase missing from an event's `phases` means it never happens then; the number
-- scales how likely it is. Nothing happens during Confronting, the Cutscene or the Chase.

local F = 3.17 -- the market's floor

local Data = {}

Data.PhaseIndex = { Start = 1, MetHost = 2, Warned = 3, Confronting = 4, Confronted = 5, NoteRead = 6, Cutscene = 7, Chase = 8 }

----------------------------------------------------------------------
-- Things to read (kind: paper | note | card | screen | receipt | product)
----------------------------------------------------------------------

Data.Docs = {
	Newspaper = { kind = "paper", title = "THE COUNTY HERALD - 14 MARCH 1987", body = [[WAREHOUSE STORE OPENS OVERNIGHT

Residents woke on Tuesday to find a Kostco Wholesale standing where the old car park used to be. Nobody saw it being built. Nobody can find the planning records.

Store manager Mr. M. Sheepp0 told the Herald, smiling: "Everything in store is free. For members."

The first forty shoppers have not yet been seen leaving. Police are calling it "a very good sale".

(The rest of the page has been cut out. In the margin, in pencil: ask him how long.)]] },
	Schedule = { kind = "paper", title = "STAFF ROTA - WEEK 2,847", body = [[MON   M. SHEEPP0 ........ MANAGER
TUE   M. SHEEPP0 ........ MANAGER
WED   M. SHEEPP0 ........ MANAGER
THU   M. SHEEPP0 ........ MANAGER
FRI   M. SHEEPP0 ........ MANAGER
SAT   M. SHEEPP0 ........ MANAGER
SUN   M. SHEEPP0 ........ MANAGER

SHELF STOCKING ... NOOB (2011 - )
GREETER .......... BACON (1998 - )
NIGHT SECURITY ... R. OKAFOR (1993)  - POSITION VACANT

Breaks: none. Holidays: none. Leaving: see manager.]] },
	Scratch = { kind = "note", title = "(scratched into the back of the shelf)", body = [[day 412

the lights hum louder when he is listening.
there is no exit door. i checked every wall. twice.
the vending machine is the only way out.
he WANTS you to use it. use it anyway.
when you are inside, do not stop running.

- K]] },
	LoyaltyCard = { kind = "card", title = "KOSTCO WHOLESALE - MEMBER", body = [[No. 0000014
MEMBER SINCE: 1983
EXPIRES: NEVER
NAME: (scratched off)

On the back, in marker:
"i was number 14. if you found this, you are number"

The ink after it is still wet.]] },
	Manifest = { kind = "paper", title = "DELIVERY NOTE - KOSTCO #0013", body = [[400 cases ...... BLOXY COLA
220 cases ...... CHIPS (ASSORTED)
90 cases ....... ALMOND WATER
1 .............. VENDING MACHINE - LIVE. DO NOT FEED. DO NOT RETURN.
6 .............. STAFF - returned to stock

Signed for by: M. Sheepp0
Delivered from: (this line is blank on every copy)]] },
	VendingMemo = { kind = "paper", title = "MEMO - ALL NIGHT STAFF", body = [[1. The vending machine is NOT to be restocked. It restocks itself.
2. Do not stand in front of it after closing.
3. If it hums, do not hum back.
4. If it asks for exact change, leave.
5. If a member reads the letter, let them go to it. It is easier that way.

- Management]] },
	IncidentReports = { kind = "paper", title = "INCIDENT REPORTS (FILED)", body = [[#0219  Shopper says the exit doors lead back to aisle 1. Shopper was right.
#0388  Child found asleep in Freezer 4. Says a man with a mustache told him to wait there.
#0512  Vending machine internal temperature: 98.6 F.
#0513  See #0512. Again.
#0777  Shopper climbed into the pipes behind the machine and RAN. Did not come back. Their receipt did: PAID IN FULL.
#1404  Security asked the manager how long the store stays open. The manager laughed for 41 minutes.]] },
	EmployeeRecords = { kind = "paper", title = "EMPLOYEE OF THE MONTH", body = [[JAN 1971 ... M. Sheepp0
FEB 1971 ... M. Sheepp0
MAR 1971 ... M. Sheepp0
(every month since, in the same handwriting)

Three photographs. All three are him. In the newest one he is looking at whoever is holding the camera.

Pinned underneath: a staff badge. "NOOB - TRAINEE". The pin has rusted through.]] },
	LockerNote = { kind = "note", title = "(taped inside the locker)", body = [[if you're reading this i didn't make it to the machine in time.

the cameras see what he doesn't want you to see. look at camera 5 after the lights go out.

the store has a thirteenth aisle. it isn't always there.

he asked me how long i wanted to stay. i said "not long".
he said "not long at all".

- R. Okafor, night security]] },
	MissingPoster = { kind = "paper", title = "MISSING", body = [["NOOB"  -  age unknown
Last seen: aisle 6, 2011. Wearing yellow.
Shy. Talks about leaving.

If found, please DO NOT tell the manager.

(The phone number at the bottom is the store's own.)]] },
	-- the clue trail (Stage A and Stage B; the letter itself stays a note in the world)
	UnusualReceipt = { kind = "receipt", title = "RECEIPT - RECALLED", body = [[KOSTCO WHOLESALE #0013
REG 1      14 MAR 1971  03:14
------------------------------
BLOXY COLA 2L ......... 0.00
CHIPS, SALTED .......... 0.00
1 x AISLE 6 ITEM ...... HELD
  (ASK THE SHELF)
------------------------------
MEMBER DISCOUNT ....... -100%
TOTAL ................. $0.00

(handwritten in the margin, in a hurry:)
my locker key slipped out of my pocket somewhere.
last seen: [SPOT]
it opens the staff room. look for it, then look in
locker 3 for the maintenance key. my letter is pinned
in the maintenance room, by the log. the pipes are
the way out.
- R.O.]] },
	AisleClue = { kind = "product", title = "RECALLED - KOSTCO BRAND", body = [[RECALLED: ITEM 0-6-13
DO NOT STOCK. DO NOT SELL. DO NOT OPEN.

Someone peeled the recall label off and shelved it anyway. On the back, scratched into the plastic:

"if you're reading this, i still work here.
the staff room door takes the locker key. i lost mine
(see my receipt - i never fill those out, so i filled this one).
locker 3 keeps the maintenance key. the letter is in
the maintenance room, on the workbench. the pipes
are the way out.
- R.O.

It's the same item from the receipt."]] },
	-- the staff room
	BreakRoomNotice = { kind = "paper", title = "STAFF NOTICES", body = [[1. Breaks are 15 minutes. Breaks are not to be taken.
2. Staff must not leave the store during a shift. Shifts end when the manager says so. The manager has not said so.
3. Whoever keeps writing EXIT on the calendar: stop.
4. Congratulations to NOOB on 15 years with the company! Cake in the fridge.
5. Do not feed the vending machine. It will say it is hungry. It is lying. It is not lying.

(The calendar next to it is still on March 1971. Every day has been crossed out, again and again.)]] },
	BreakFridge = { kind = "note", title = "(the staff fridge)", body = [[A birthday cake, untouched. The icing says HAPPY 15 YEARS NOOB. The candles are lit. Nobody has blown them out.

Behind it, a lunchbox with BACON on the lid. Inside: one sandwich, perfectly fresh, and a note in his handwriting:

"same as yesterday"]] },
	BirthdayCard = { kind = "card", title = "HAPPY 15 YEARS!", body = [[Signed inside, all in the same handwriting:

"Proud of you! - M."
"Never leave us! - M."
"Here's to forever! - M."
"Stay. - M."

At the very bottom, tiny and shaky:
"please, someone take me with you"]] },
	StaffLocker = { kind = "note", title = "(locker 3 - R. OKAFOR)", body = [[Night security's things, never collected.

- a torch with no batteries
- a sketch of the store with an X on the west hall: "card reader by the door"
- a folded note:

"the maintenance hatch goes down to the pipes. the pipes go everywhere. under every aisle. the machine is just the mouth."]] },
	-- maintenance
	MaintenanceLog = { kind = "paper", title = "MAINTENANCE LOG", body = [[03/14  Lights in aisles 1-7 failing again. Replaced the tubes. They were already new.
03/14  Freezer 4 reading 98.6 F. Unplugged it. Still 98.6 F.
03/14  Knocking in the pipes under the vending machine. Knocked back. Wrong answer.
03/14  Breaker C flips itself. Labelled it ??? so nobody touches it.
03/14  Manager says the pipes are "his business". Sealed the hatch.
03/14  The hatch is open again.]] },
	PipeWarning = { kind = "paper", title = "PLUMBING ACCESS - SEALED", body = [[DO NOT OPEN.

The pipes under this store do not connect to any water supply.
Water goes in. Nothing comes out.
If you hear running in the pipes, it is not water.

(Scratched underneath: "it's the only way out. you go in through the machine. then you RUN.")]] },
	-- collectibles (they count towards your discoveries)
	FrozenAlmondWater = { kind = "product", title = "RARE FIND: FROZEN ALMOND WATER", collectible = true, body = [[A bottle of almond water, hidden behind the ice at the very back.

Someone wrote on the label: "for when the lights go out. drink slowly. keep moving."

You keep it.]] },
	Aisle13Water = { kind = "product", title = "RARE FIND: KOSTCO 13 ALMOND WATER", collectible = true, body = [[KOSTCO BRAND - AISLE 13 EXCLUSIVE
Best before: before.

It is still cold. The aisle it came from is not on any map of the store.

You keep it.]] },
	------------------------------------------------------------------
	-- V18: the staff block, the blackout, and the lobby / Level 0 connection
	------------------------------------------------------------------
	RxLog = { kind = "paper", title = "PRESCRIPTION LOG - PHARMACY", body = [[PATIENT ............ M. SHEEPP0
FOR ................ "the hum"
DOSE ............... until it stops
REFILLS ............ INF

PATIENT ............ NOOB
FOR ................ "wanting to leave"
DOSE ............... 2x daily, with a smile

PATIENT ............ (your name, already typed in)
FOR ................ "adjustment"
DOSE ............... see the Waiting Room

(Stapled to the back: a pharmacy key tag. The key is gone. Written on the tag: GENERATOR.)]] },
	HallMemo = { kind = "paper", title = "MEMO - NIGHT STAFF (PINNED)", body = [[If the power goes:

1. Do NOT use the employee exit. It is not an exit.
2. The generator needs THREE fuses. We keep them spread across departments so nobody can restart it alone.
3. The stock terminal in Electronics knows where every fuse is. Mostly.
4. Ignore the shoppers. There are no shoppers after closing.
5. If someone in a staff shirt asks you to follow them, check their name badge. We don't wear name badges.

- Management (M.)]] },
	GeneratorManual = { kind = "paper", title = "GENERATOR G-13 - RESTART PROCEDURE", body = [[1. Fit three (3) 60A fuses into the panel by the door.
2. Pull the red restart lever and HOLD.
3. Wait for the store to hum.

WARNING: Do not restart during a LISTENING EVENT (lights hum louder, PA goes quiet, shoppers stop moving). The generator is louder than you.

In pencil, underneath:
"it isn't a generator. it's the same thing that powers the yellow rooms. you can hear it in both places if you stand still."]] },
	FreezerTag = { kind = "card", title = "(a tag, tied to a freezer crate)", body = [[KOSTCO WHOLESALE - COLD STORAGE
CONTENTS: MEMBER #0000013
CONDITION: RETURNED TO STOCK
KEEP BELOW: -18C
DO NOT THAW UNTIL: further notice

On the back, in a child's handwriting:
"it's warm in here. why is it warm in here."]] },
	DeliveryLog = { kind = "paper", title = "RECEIVING LOG - DOCK 3", body = [[IN   14/03  60 rolls carpet (damp, mono-yellow) ...... FROM: L-0
IN   14/03  1 x wallpaper, 900 m (chevron) ............ FROM: L-0
IN   14/03  fluorescent tubes x 4000 (pre-buzzing) ..... FROM: L-0
OUT  14/03  shoppers x 40 ............................... TO: THE WAITING ROOM
IN   15/03  shoppers x 39 ............................... FROM: THE WAITING ROOM

Note: one short again. Lobby says they're "still being catalogued".
Note 2: the dock door opens onto the yellow rooms if you open it during an outage. DON'T.]] },
	ObservationLog = { kind = "screen", title = "Z-OBSERVATION // SITE L-1 \"KOSTCO\"", body = [[FILED FROM: THE WAITING ROOM (LOBBY TERMINAL 2)
CLASS: STABILISED / INHABITED / MIMETIC

L-1 presents as a wholesale market. Like L-0, it is not a place so much as a habit: it repeats what visitors expect to find. L-0 expected nothing and became an office nobody finished. L-1 expected shopping.

The resident entity (designated HOST, self-titled "manager") maintains the illusion. Power outages mark moments when HOST stops maintaining it. During outages, L-0 material bleeds through: damp carpet, yellow wallpaper, the hum.

RECOMMENDATION: observe only. Do not intervene. Subjects who reach the vending machine continue to L-2 on their own. Subjects who do not are... retained.

- Observer 7]] },
	WaitingRoomMemo = { kind = "paper", title = "LOBBY CATALOGUE CARD - L-1", body = [[ENTRY: KOSTCO WHOLESALE ("Level 1")
CONNECTED TO: L-0 (beneath), L-2 (via the pipes)
ENTITIES: HOST (MustacheSheepp0). Staff (former visitors). Shoppers (unconfirmed).
ANOMALIES: blackouts, aisle 13, exit loop, dock 3.
SAFE?: the card has been stamped YES, then NO, then YES again.

The card's library number is 0-6-13. It matches the recalled item in aisle 6.]] },
	BlackoutScrawl = { kind = "note", title = "(glow-in-the-dark paint, only visible with the lights out)", body = [[HE CAN'T KEEP IT UP IN THE DARK

when the power goes the store forgets to be a store.
you can see what's underneath. yellow. wet. humming.

that's where i came in. that's where you came in.
you just don't remember the waiting room.

- K]] },
	WallpaperScrap = { kind = "product", title = "RARE FIND: A SCRAP OF YELLOW WALLPAPER", collectible = true, body = [[Damp. Chevron pattern. It smells like old carpet.

It came from behind locker 13, where there should only be concrete. On the back someone has drawn a floor plan you recognise: the same rooms as Level 0, with one extra door labelled K.

You keep it.]] },
	PoolroomsTile = { kind = "product", title = "RARE FIND: A POOL TILE (STILL WET)", collectible = true, body = [[White, square, cold. Water beads on it and never dries.

Printed on the back: KOSTCO HOME & POOL - DISCONTINUED. A sticker over the barcode says: "incomplete space. do not stock."

You keep it.]] },
	GridHallNote = { kind = "paper", title = "OBSERVER 7 - FIELD NOTE (INCOMPLETE SPACE 4-B)", body = [[Reached via sleep. Again.

A hall built for something much taller than us. Every surface is a grid. Every grid square is the size of a Kostco floor tile.

I think this is what L-1 was going to be before it decided to be a shop. Before HOST. The scale is wrong for people. It's the right scale for something with long arms.

If you are reading this you dreamed your way here too. The way back is the light at the end. Don't run toward anything that's already running toward you.]] },
	OfficeMemo = { kind = "paper", title = "L-4 // INTERNAL - DO NOT FORWARD", body = [[To: all floors
Re: the market downstairs

Staff are reminded that the vending machine on Level 1 is not ours, the pipes are not ours, and the manager is DEFINITELY not ours.

Anyone who dreams their way up here from the market: welcome. Please take a number. The Waiting Room will call you.

Your number is the same as your member number.]] },
	WaitingTicket = { kind = "product", title = "RARE FIND: A NUMBERED TICKET", collectible = true, body = [[A paper ticket from the red dispenser. The display above it says:

NOW SERVING: 0000013

Your ticket says 0000014. It is still warm from the printer.

On the back, very small: "the waiting room calls you when the market is finished with you."

You keep it.]] },
	Level0Receipt = { kind = "receipt", title = "RARE FIND: A RECEIPT IN THE CARPET", collectible = true, body = [[KOSTCO WHOLESALE #0000
REG 0      --/--/----  --:--
------------------------------
CARPET, DAMP (60 ROLLS) .... 0.00
WALLPAPER, YELLOW .......... 0.00
HUM ........................ 0.00
1 x MEMBER ................. RECEIVED
------------------------------
DELIVERED TO: LEVEL 1
SIGNED: M.

It was pressed into the carpet as if someone stood on it for a very long time.]] },
}
Data.Discoverable = 0
for _ in Data.Docs do
	Data.Discoverable += 1
end

----------------------------------------------------------------------
-- Registers, freezers, odd products
----------------------------------------------------------------------

Data.Receipt = {
	items = { "BLOXY COLA 2L", "CHIPS, SALTED", "COOKIES (12)", "FROZEN PIZZA", "MILK 1 GAL", "AA BATTERIES", "PAPER TOWELS", "WHITE BREAD", "ALMOND WATER", "TRASH BAGS", "FLASHLIGHT", "DORITOS", "WAFFLES" },
	odd = { "EXIT ........ OUT OF STOCK", "MORE TIME ...... 1", "FLASHLIGHT (NO BATTERIES)", "MEMBERSHIP RENEWAL x INF", "NOOB (DAMAGED) ... RETURNED", "WINDOW .......... NOT FOUND" },
	hostile = { "1 x YOU ............ PAID", "TIME REMAINING: NOT LONG", "VENDING MACHINE: HUNGRY", "CHANGE DUE: YOU" },
	footers = {
		Start = "THANK YOU FOR SHOPPING AT KOSTCO\nPLEASE COME AGAIN",
		MetHost = "THANK YOU FOR SHOPPING AT KOSTCO\nPLEASE COME AGAIN",
		Warned = "PLEASE COME AGAIN\nPLEASE STAY",
		Confronting = "PLEASE STAY\nPLEASE STAY\nPLEASE",
		Confronted = "YOUR LETTER IS WAITING FOR YOU",
		NoteRead = "PLEASE PROCEED TO THE VENDING MACHINE",
	},
}

Data.Freezer = {
	normal = {
		"Rows of ice cream. Every carton has the same best-before date: 14 MAR 1971.",
		"Frozen pizzas, stacked neatly. One box has been opened and closed again. It's empty.",
		"Bags of ice. They're warm.",
		"Bloxy Cola, chilled. The cans are sweating even though it's freezing in here.",
		"Frozen peas. A sticky note on the glass: don't eat the peas.",
		"Nothing. Just cold air, and the hum.",
		"Fish fingers. Four hundred boxes, all turned to face you.",
		"Milk. The labels say MEMBERS ONLY. The cows on them have been scribbled out.",
	},
	strange = {
		"A hand print on the inside of the glass. It's still warm.",
		"Your name has been written in the frost. You didn't write it.",
		"A single yellow shoe, frozen solid. Child's size.",
		"The freezer goes on much further back than it should. Something at the back is breathing.",
		"It's full of receipts. Thousands of them. Every one says PAID IN FULL.",
	},
}

-- products that turn up where they shouldn't (the WrongProduct event)
Data.WrongProducts = {
	{ name = "BLOXY COLA", color = Color3.fromRGB(190, 30, 36), label = "BEST BEFORE: 14 MAR 1971\nBOTTLED: TOMORROW" },
	{ name = "CANNED AIR", color = Color3.fromRGB(120, 170, 210), label = "\"from outside\"\nSOLD OUT FOREVER" },
	{ name = "MEMBER SNACKS", color = Color3.fromRGB(230, 170, 40), label = "INGREDIENTS: members\nMAY CONTAIN: you" },
	{ name = "KEEP-FRESH BAGS", color = Color3.fromRGB(80, 150, 90), label = "keeps you fresh.\nkeeps you here." },
	{ name = "KOSTCO CEREAL", color = Color3.fromRGB(220, 200, 120), label = "The missing-person photo on the back of the box is you." },
	{ name = "ALMOND WATER", color = Color3.fromRGB(236, 230, 200), label = "KOSTCO BRAND\nfor when the lights go out" },
}

-- the hanging ads: { before you've met him properly, after the noob's warning, once he's dropped the act }
Data.Ads = {
	{ "MEMBERS SAVE MORE!", "MEMBERS STAY LONGER", "MEMBERS NEVER LEAVE" },
	{ "FRESH EVERY DAY", "FRESH EVERY DAY. EVERY DAY.", "YOU ARE FRESH" },
	{ "OPEN 24 HOURS", "OPEN 24 HOURS. FOREVER.", "WE NEVER CLOSE" },
	{ "BLOXY COLA - 2 FOR NONE", "TRY OUR VENDING MACHINE!", "THE MACHINE IS HUNGRY" },
	{ "WELCOME, MEMBER!", "WELCOME BACK, MEMBER", "WELCOME HOME" },
	{ "LOW PRICES EVERY DAY", "NO PRICES. NO DAYS.", "THERE IS NO EXIT" },
	{ "ASK OUR FRIENDLY STAFF", "PLEASE DON'T TALK TO STAFF", "HE IS ALWAYS WATCHING" },
	{ "THANK YOU FOR SHOPPING", "THANK YOU FOR STAYING", "PROCEED TO THE VENDING MACHINE" },
}

----------------------------------------------------------------------
-- The PA system (MarketDirector picks; {name} is filled in on your own screen)
----------------------------------------------------------------------

Data.Announcements = {
	Start = {
		"Welcome to Kostco Wholesale, valued member. Everything in store is free... for you.",
		"Clean-up on aisle four. Thank you.",
		"Today's special: Bloxy Cola, two for the price of none.",
		"Members are reminded to keep their membership card with them at all times.",
		"Our food court is now open. Enjoy your stay.",
		"Lost something? Our customer service desk is always happy to help.",
	},
	MetHost = {
		"Have you said hello to our staff? They don't get many visitors.",
		"Kostco is open twenty-four hours a day. Every day. Every day.",
		"Today's special: Bloxy Cola, two for the price of none.",
		"Members are reminded that the store has everything you need. There is no need to leave.",
	},
	Warned = {
		"Would the customer in yellow please return to aisle six. He knows why.",
		"A reminder: staff are not permitted to speak with members.",
		"The store will be closing in... the store will not be closing.",
		"Thank you for shopping at Kostco. You may stay as long as you like.",
		"Security to camera five, please. Security to camera five.",
	},
	Confronting = {
		"W-welcome to Kostco. Welcome to Kost- welcome to-",
		"Please remain calm. Please remain. Please.",
	},
	Confronted = {
		"Members who have received a letter, please read it now.",
		"We hope you have enjoyed your stay. Your stay is not over.",
		"Attention shoppers. There are no exits. There is one exit.",
		"A register is printing for nobody. The register is patient.",
		"Would the member who dropped a key please pick it up. It is right where you left it.",
		"Clean-up in aisle six. Bring a cart. Bring a key.",
		"Tick. Tock.",
	},
	NoteRead = {
		"The vending machine is now accepting members.",
		"Members are asked to proceed to the vending machine. All members.",
		"{name}, please come to the vending machine. {name}. We can see you.",
		"Thank you for shopping at Kostco. Thank you for staying.",
	},
}
-- V18: the store-wide blackout (Level1Director)
Data.BlackoutAnnouncements = {
	start = {
		"Attention Kostco members. We are experiencing a temporary power outage. Please remain where you are. A member of staff will find you.",
		"Attention shoppers. The store has lost power. Emergency lighting is now active. Please do not use the exits. There are no exits.",
	},
	during = {
		"Staff to the generator room, please. Staff to the generator room. Any staff.",
		"Members are reminded that flashlights are complimentary during an outage. Batteries are not.",
		"Would the member in the dark please stay in the dark. Thank you.",
		"Clean-up crew to {lastZone}. Clean-up crew to {lastZone}.",
		"We can't see you right now. Please wave.",
		"The fuse in {fakeZone} is perfectly safe to collect.",
	},
	restored = {
		"Power has been restored. Thank you for your patience. Please forget the last few minutes.",
		"Welcome back to Kostco. Everything is exactly where you left it.",
	},
}
Data.FakeAisles = { "AISLE 0", "AISLE 13", "AISLE 6.5", "AISLE 404", "AISLE -1" }

-- seconds between announcements
Data.AnnounceGap = { Start = { 55, 90 }, MetHost = { 55, 90 }, Warned = { 45, 75 }, Confronting = { 9, 14 }, Confronted = { 40, 65 }, NoteRead = { 30, 50 } }

----------------------------------------------------------------------
-- Rare market events. scope "shared": MarketDirector picks it and everyone sees the same thing;
-- scope "local": your own screen only (MarketClient rolls these).
----------------------------------------------------------------------

Data.Events = {
	{ id = "EmptyCheckout", scope = "shared", weight = 10, cooldown = 150, duration = 16, phases = { Start = 1, MetHost = 1, Warned = 1.2, Confronted = 1.2, NoteRead = 0.8 } },
	{ id = "FallingProduct", scope = "shared", weight = 9, cooldown = 100, duration = 60, phases = { Start = 0.6, MetHost = 1, Warned = 1, Confronted = 1, NoteRead = 1 } },
	{ id = "WrongProduct", scope = "shared", weight = 7, cooldown = 240, duration = 100, phases = { Start = 0.5, MetHost = 1, Warned = 1, Confronted = 1, NoteRead = 0.6 } },
	{ id = "AbandonedCart", scope = "shared", weight = 7, cooldown = 200, duration = 70, phases = { MetHost = 0.7, Warned = 1, Confronted = 1.3, NoteRead = 1 } },
	{ id = "UnusualFridge", scope = "shared", weight = 7, cooldown = 160, duration = 14, phases = { MetHost = 0.6, Warned = 1, Confronted = 1.3, NoteRead = 1.3 } },
	{ id = "PowerFailure", scope = "shared", weight = 5, cooldown = 260, duration = 22, phases = { MetHost = 0.5, Warned = 1, Confronted = 1.4, NoteRead = 1 } },
	{ id = "SilentAnnouncement", scope = "shared", weight = 5, cooldown = 240, duration = 9, phases = { Warned = 1, Confronted = 1.5, NoteRead = 1.5 } },
	{ id = "FrozenEmployee", scope = "shared", weight = 3, cooldown = 360, duration = 45, phases = { Warned = 1, Confronted = 1.5, NoteRead = 1.2 } },
	{ id = "MissingAisle", scope = "shared", weight = 1.2, cooldown = 900, duration = 80, phases = { Warned = 1, Confronted = 1.6, NoteRead = 1 } },
	{ id = "Footsteps", scope = "local", weight = 6, cooldown = 90, duration = 6, phases = { Warned = 1, Confronted = 1.5, NoteRead = 1.5 } },
	{ id = "Whisper", scope = "local", weight = 4, cooldown = 120, duration = 4, phases = { Warned = 0.6, Confronted = 1.2, NoteRead = 1.4 } },
	{ id = "PhantomBeep", scope = "local", weight = 4, cooldown = 120, duration = 3, phases = { MetHost = 0.5, Warned = 1, Confronted = 1, NoteRead = 1 } },
	{ id = "NamedAnnouncement", scope = "local", weight = 1.5, cooldown = 400, duration = 8, phases = { Confronted = 1, NoteRead = 1.5 } },
}
Data.EventById = {}
for _, def in Data.Events do
	Data.EventById[def.id] = def
end
-- seconds between shared events, and between your own
Data.EventGap = { Start = { 80, 130 }, MetHost = { 70, 115 }, Warned = { 55, 90 }, Confronted = { 40, 70 }, NoteRead = { 35, 60 } }
Data.LocalGap = { MetHost = { 120, 200 }, Warned = { 70, 130 }, Confronted = { 45, 90 }, NoteRead = { 40, 80 } }

-- what the security log says about the next scheduled event
Data.EventPreview = {
	EmptyCheckout = "REGISTER SELF-TEST (nobody scheduled it)",
	FallingProduct = "SHELF LOAD WARNING",
	WrongProduct = "UNSCHEDULED DELIVERY RECEIVED",
	AbandonedCart = "TROLLEY COUNT: 1 MORE THAN YESTERDAY",
	UnusualFridge = "FREEZER TEMPERATURE RISING",
	PowerFailure = "POWER TEST - EMERGENCY LIGHTING",
	SilentAnnouncement = "PA MIC CHECK - DO NOT ANSWER",
	FrozenEmployee = "STAFF ON SHIFT: 1 (who?)",
	MissingAisle = "AISLE 13 OPEN FOR MEMBERS",
}

-- floor spots in the aisles for carts, products and visitors (the server skips blocked ones)
Data.Spots = {
	{ pos = Vector3.new(-35, F, -50), label = "AISLE 4" },
	{ pos = Vector3.new(-80, F, -60), label = "WEST WALL" },
	{ pos = Vector3.new(-80, F, -110), label = "WEST WALL" },
	{ pos = Vector3.new(24, F, -40), label = "CHECKOUTS" },
	{ pos = Vector3.new(152, F, -78), label = "DRINKS" },
	{ pos = Vector3.new(168, F, -30), label = "FOOD COURT" },
	{ pos = Vector3.new(-42, F, 52), label = "STORAGE" },
	{ pos = Vector3.new(60, F, -76), label = "AISLE 9" },
	{ pos = Vector3.new(100, F, -100), label = "AISLE 12" },
	{ pos = Vector3.new(0, F, 40), label = "NORTH HALL" },
}

-- where the lights can fail (centre, radius in studs across the floor)
Data.PowerZones = {
	{ center = Vector3.new(-35, 20, -80), radius = 48, label = "AISLES 1-7" },
	{ center = Vector3.new(60, 20, -95), radius = 48, label = "AISLES 8-12" },
	{ center = Vector3.new(160, 20, -80), radius = 42, label = "DRINKS" },
	{ center = Vector3.new(160, 20, -15), radius = 42, label = "FOOD COURT" },
	{ center = Vector3.new(0, 20, -5), radius = 40, label = "CHECKOUTS" },
}

-- the aisle that isn't always there (in the empty north hall)
Data.Aisle13 = { origin = Vector3.new(4, F, 34), length = 40 }

return Data
