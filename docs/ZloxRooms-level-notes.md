# The ZloxRooms: Level Notes

The reference for building new levels and keeping the whole game consistent: the route between levels, the
story so far, how each level works, the shared rules, the visual style, and a checklist for new levels.

**Last updated:** 2026-11-23

**How far to trust each fact:**

| Tag | Meaning |
|---|---|
| `[LIVE]` | Read directly from the open Studio place on 2026-11-23 (Lobby and Level 0). |
| `[REPORT]` | From the build reports. Level 1 wasn't open, so all Level 1 facts carry this tag (as of version 54). |
| `[IDEA]` | A suggestion. **Not in the game and not canon until you choose it.** |

Nothing in these notes has been published. All levels below are saved versions only.

---

## 1. Fix these first: where the levels don't connect yet

| # | Problem | Why it matters | Suggested fix |
|---|---|---|---|
| 1 | **Level 0 → Level 1 drops the private party.** `Level0Director` line 873 teleports with no reserved server. `[LIVE]` | A private crew can land in a public Level 1 server with strangers, possibly mid-story, because Level 1's story is shared per server. | Reserve one Level 1 server per run and reuse its code on retries. |
| 2 | **Level 1 has two different descriptions.** Level 0's documents say concrete storage and stairs. The Lobby and the real level are an abandoned market. `[LIVE]` | The first thing players read about Level 1 is wrong when they arrive. | See section 4, "Decisions needed". |
| 3 | **The route to Level ??? is described wrongly.** The Lobby says it's reachable from inside Level 0, but Level 0's old teleporter is disabled (script off, CanTouch off). The working route is Level 1's tunnel door. `[LIVE]` `[REPORT]` | Players get a false clue. | Update the Lobby's ??? dossier, or restore a secret Level 0 route later. |
| 4 | **Level ??? ignores lives.** It receives them but doesn't use them. `[REPORT]` | The 8-life system stops at Level 1. | Add `LivesService` / `LivesClient` there, or decide lives reset. |
| 5 | **No way back to the Dispatch Hall.** Level 0 has no reference to the Lobby place. `[LIVE]` Level 1 is unchecked. | Finishing or quitting a run means leaving the game. | Add a return route at game over and at the end of the last level. |
| 6 | **Movement and camera change between places.** Lobby: third person, walk 16. Level 0: locked first person, walk 12, sprint 24. Level 1: first person. `[LIVE]` `[REPORT]` | Can feel like separate games. | Keep it and make it a story beat (the camcorder goes on at transfer), or match the speeds. |
| 7 | **Hall ↔ room teleports have never run on a live server.** Studio can't host reserved servers. | The core party flow is unproven until published. | After publishing, form a party on one account and join from a second. |

---

## 2. Game map

| Place | Place ID | Last known save | Role |
|---|---|---|---|
| **[Recontinued] The ZloxRooms** (Lobby) | `15911671174` | v101 | Dispatch Hall and private observation rooms |
| **Level 0** | `15911693431` | v166 | "The Building Remembers": survival, find the real exit |
| **Level 1** | `15911804376` | v54 | The market: story level with a trap and a chase |
| **???** | `15940098142` | Not inspected | Next level after Level 1 |

Universe ID: `5501944696`

```text
Join game
   |
   v
DISPATCH HALL (public lobby server)
   |  form or join a party at a terminal
   v
OBSERVATION ROOM (one reserved server per party)
   |  everyone READY -> leader starts -> 10 s countdown
   v
LEVEL 0 (reserved server for the crew)
   |  breaker -> real exit -> 30 s motor -> step through
   |  sends lives  **currently lands in a PUBLIC server, see section 1**
   v
LEVEL 1 (the market)
   |  story -> vending machine cutscene -> tunnel chase -> door
   |  sends lives, private server for those who escape
   v
LEVEL ??? (not built into the lives system yet)
```

**Naming trap:** the Backrooms name for Level 0 is "The Lobby", and the Lobby's dossier uses it. To avoid
confusion, always call the hub place the **Dispatch Hall** in-game and in notes.

---

## 3. The story so far (canon)

### The setting

- **Site-0** is the **Backrooms Research Division** facility. The Dispatch Wing is on **Sublevel 4**. `[LIVE]`
- Crews ("expeditions") form at dispatch, wait in sealed observation rooms, and transfer through one-way doors.
- Players are **field researchers**. Their official status is "expendable".
- **Specimen Chamber 0-A** is a sealed piece of Level 0 kept behind glass in the hall.
- **Async Holdings** appears on a Level 0 visitor badge: "ASYNC HOLDINGS - FLOOR 0". `[LIVE]`

### Key events

- **Incident 0-117, 03:14 (all clocks).** The hum in Chamber 0-A rose eleven decibels and the lights turned
  yellow. Fourteen researchers on the dispatch floor smelled damp carpet. When the lights recovered, the chamber
  was empty and the fourteen were on the camera feeds, walking a hallway the facility doesn't have. `[LIVE]`
- **Camera 09** recorded a figure approaching and looking into the lens. It was removed from rotation:
  "DO NOT RESTORE CAMERA 09." `[LIVE]`
- **PA cards in Level 0** are dated 1996, 2003, 2009 and 2014. `[LIVE]`
- **The Level 1 noob** has been trapped in the market for 15 years. `[REPORT]`

### People

| Name | Where | What we know |
|---|---|---|
| **MustacheSheepp0** | Level 1 | The friendly market host, actually the villain. The market is the host's world. |
| **Sad noob** | Level 1 | Warns players, begs to be taken along, gets eaten in the cutscene. |
| **Sad Bacon** | Level 1 | Says "He lets us shop here. Forever." Stares at the vending machine. |
| **R. Okafor** | Level 1 | Has a locker in the break room. |
| **M. Okafor** | Level 0 | On the visitor sign-in sheet, signed in and out. |
| **D. West** | Level 0 | Visitor sheet, signed in and out. Possibly Dana, unconfirmed. |
| **K. Lindh, A. Voss** | Level 0 | Signed in, **never signed out**. Possibly Kei and Ash, unconfirmed. |
| **Dana, Marcus** | Level 0 | Marcus came back "walking wrong": a mimic. Dana taught the locker rule. |
| **Kei, Ash** | Level 0 | Chat logs. Someone else logged in as Ash. |
| **The Wanderer** | Level 0 | Unnamed author of the survival notes. |

### Entities

| Entity | Level | Rules |
|---|---|---|
| **Scrap** (Scrap Monster) | 0 | About 13 ft. Hunts by sight and sound only and has to find you. |
| **Mimics** | 0 | Copies of a player with their name. Freeze when watched, rush when close. |
| **Wall smiles** | 0 | Appear after long stretches at zero sanity. They only watch. |
| **The Observer** | 0 | Distant figure, this client only. Harmless, leaves when approached. |
| **The red-coat chair** | 0 | Turns up a little closer after blackouts. Never hurts anyone. |
| **Specimen figure** | Hall | Black silhouette in Chamber 0-A. Gone once you look away. |
| **The transformed host** | 1 | Eats the noob and chases players through the tunnel. |

### Recurring motifs (reuse these in every level)

- **03:14**: Incident 0-117, and the stopped clock in Level 1's security room.
- **03:12:47**: Level 0's backwards watch and the log where "occupants" goes from 1 to 2.
- **14 and 15**: 14 researchers lost; Level 0's headcount goes 14, 14, **15**; "#14 WAS HERE" in Level 1's tunnel; the noob's 15 years.
- **Almond water**: the one safe drink. In the Dispatch Hall, the observation rooms and Level 0; not confirmed in Level 1.
- **The hum**: "not coming from the lights".
- **Headcounts that come out wrong.**
- **Chairs that move or face the wrong way.**
- **Something wearing your clothes or using your name.**
- **Camera feeds showing what can't be there**: CAM 09, CAM 13 / Aisle 13.
- **"Don't trust me"** in your own voice.
- **Doors that lie**: three EXIT signs in Level 0, and Level 1's exit that loops back to aisle 1.

### Other levels mentioned in-game

Level 0's `levels_index.txt` lists: **0** yellow halls, **1** concrete storage with running water, **2** pipes and
heat, very narrow, **3** electrical station, loud, **37** pool rooms with no entities, and **!** "DO NOT SEARCH FOR
THIS ONE". New levels can build on these without contradicting anything. `[LIVE]`

---

## 4. Decisions needed

Each one affects future writing. Recommendations are `[IDEA]` until you pick them.

1. **What is Level 1?**
   Recommended: keep both. Surveyors logged it as concrete storage with running water; the host has since dressed
   it up as a market. The plumbing tunnel and maintenance area are the original level showing through, so
   Level 0's documents stay true and become foreshadowing.
2. **What is Level ???**
   Recommended: treat it as the **"!"** entry in `levels_index.txt`, the one you're told not to search for.
3. **Who are Async Holdings?**
   Recommended: the company that owned the building before it became Level 0, with the Research Division founded
   to investigate what happened.
4. **How do 03:12:47 and 03:14 connect?**
   Recommended: the extra occupant appears at 03:12:47, and the breach follows at 03:14.
5. **Who are the fourteen?**
   Recommended: the lost researchers are the people in Level 0's records, and the fifteenth name in the headcount
   is whatever came back with them.
6. **Are M. Okafor and R. Okafor related?**
   Recommended: siblings, one searching for the other across levels. This gives players a thread to follow.
7. **What happens at game over?** Level 0 restarts the level. Level 1 refills 8 lives and continues the story.
   Choose a rule for new levels, or decide per level type (survival restarts, story continues).

---

## 5. Level by level

### Dispatch Hall and observation rooms (Lobby place)

**Purpose:** first impression, party forming, and the setup of the story. `[LIVE]`

**Modes.** The same place runs two ways:
- **Lobby** (public server): keeps `Workspace.Site0Lobby`, removes the room.
- **Room** (reserved server with no owner): keeps `Workspace.ObservationRoom`, removes the hall.

**Dispatch Hall contains:**
- Arrival corridor: elevator, lockers, bench, UV decontamination arches.
- Dispatch island: 4 terminals and a 4-sided expedition board. 2 more wall terminals.
- Observation window into Specimen Chamber 0-A.
- Security station with camera feeds, research corner, facility map, records archive.
- Sealed keycard doors, warning posters, beacons, almond water cooler.

**Intro:** about 20 s, first join only, skippable, visible only to that player. Shots: specimen chamber, Incident
0-117 monitors, the hall with a PA call, arrivals with the player's name, title card.

**Terminals:** the camera glides to the monitor and the interface is drawn on it.
- Dispatch: Active Expeditions, Form New Expedition, Level Dossiers, Incident Archive (6 files).
- Party console: crew, ready state, destination, crew limit, access, start / abort, leave, manage members.
- Exit: LOG OFF, STEP AWAY, Backspace, gamepad B, or a walk key.

**Observation room contains:** 12-monitor camera wall, 3 party consoles, physical departure console, briefing
table, party display over the transfer door, room sign, crew name tags, beacons.

**Party rules (all server-checked):**
- Crew limit 1–8, default 4. Access OPEN, FRIENDS or CLOSED. 8 s cooldown on forming a party.
- The leader sets destination (resets READY), limit and access, starts or aborts, removes members, and can hand over leadership.
- If the leader leaves, the longest-standing member takes over. The creator gets 30 s to arrive first.
- Start requires everyone READY, then a **10 s countdown**.
- Countdown cancels if anyone un-readies, leaves, disconnects or arrives, or the leader aborts.
- Disconnected players can rejoin for 5 minutes while the crew is still there.
- Empty rooms close and leave the browser.

**Cross-server data (MemoryStore):**
- `Site0Parties_v1`: partyId → listing. Refreshed every 8 s, expires after 45 s.
- `Site0PartyServers_v1`: private server ID → party record.
- MessagingService topic `Site0Dispatch_v1`: departure announcements.
- Access codes stay on servers. Clients only see party IDs.

**Scripts:** `ServerScriptService.LobbyServer`, `StarterPlayerScripts.LobbyClient`,
`ReplicatedFirst.TransferArrival`, `ReplicatedStorage.Lobby` (Config, UI, Terminals, Displays, Ambience, Intro,
VHSFeed, Sounds, Remotes).

**To add a destination:** add it to `ReplicatedStorage.Lobby.Config.Destinations`. Use `available = false` with a
`lockedReason` until the Lobby should offer it directly.

**Visual pass (v79; restore points v77 and v73):** Realistic lighting, five texture-mapped MaterialVariants
(`Site0PolishedPorcelain`, `Site0SatinSteel`, `Site0SatinWallPanel`, `Site0AcousticCeiling`, `Site0SatinLaminate`),
light-reactive particle haze, and a vignette in `LobbyVisuals`. Beam shafts are removed. Roblox has no native
volumetric lights. **Do not rerun `CinematicPass`:** it restores the old yellow look.

**Floor, camera and HUD (v85; restore point v83):** `Site0Lobby.FloorTiles` holds 290 beveled Blender MeshPart tiles
(asset `135646938466780`, source `Exports/Site0PorcelainTile.glb`) with color, normal and roughness maps. They don't
collide; the original floor slab still does. `LobbyReflections` builds a client-only mirrored room under the glossy
floor and turns itself off on low settings or slow computers. `LobbyPlayerView` adds the first-person body camera,
instrument HUD, facility prompts and **M** for the cursor.

**Company walls and creature (v101; restore points v100 and v98):** `WallKit.CorpWalls` holds Blender moulded panels,
wainscot and frieze with Cycles-baked soft shadows (assets `77917328184543`, `104930078688192`, `114337433587524`,
`117589790509617`). They stop at pillars and doors. Runtime wall trim was removed. The intro's specimen is a sculpted
15.5k-triangle Blender creature (asset `81885140098862`) at `SpecimenChamber.SpecimenFigure.Creature`; the old block
figure is in `LobbyEditorTools.OldSpecimenFigure`. Roblox has no real-time ray tracing. A ForgeGUI directory sign was
generated (job `job_mcp_990b3df6-aafc-4330-9261-37e30c61df37`, 10 credits) but is not installed because its preview
wasn't available to check the spelling.

**Facility Archive (v71):** a 26-article wiki on the Records computers and dispatch terminals. Articles live in
`ServerStorage.LobbyWikiData`; sealed ones unlock from the Level 0 journal. **Read
[LOBBY_CANON_LORE_BIBLE.md](LOBBY_CANON_LORE_BIBLE.md) before adding lore.** Full results are in
[lobby-cinematic-report.md](lobby-cinematic-report.md).

---

### Level 0: The Building Remembers

**Purpose:** teach the game's core survival rules and make players feel hunted. Target run: 12–20 minutes.

**Core loop:** `[LIVE]`
1. Explore and find the maintenance code (terminals, phone).
2. Open Maintenance and throw the **main breaker**. Exits are SEALED until then.
3. Work out which of the **three EXIT doors** is real. Clues: it answers a knock with the same number, evenly
   spaced; the Maintenance board; a terminal file; a sign that pulses during blackouts.
4. Start the **release motor**: 30 loud seconds, heard up to 520 studs, and it draws Scrap.
5. Step into the dark doorway. After a 3 s tape stop, the whole server goes to Level 1.

**Player numbers:** `[LIVE]`

| Setting | Value |
|---|---|
| Walk / sprint | 12 / 24 |
| Stamina / refill | 10 s / 9 s |
| Lives | 8 start, 8 max |
| Earn a life | 3 escapes (once per 3 min), plus other rewards |
| Game over | "TAPE ENDED", level restarts after 12 s |
| Sanity | Shared by the server, 100 to 0 |
| Hallucinations | After 3 min and below 60 sanity |
| Blackouts | First at 75–90 s, then every 150–270 s, 7–13 s long |
| Almond water | 14 bottles, +20 sanity, respawn after 75 s |

**Scrap's numbers** (`ReplicatedStorage.ScrapMonster.Config`): `[LIVE]`

| Setting | Value |
|---|---|
| Speeds | Patrol 8.5, investigate 12–15, search 10.5, chase 17.5 → 20.5 |
| Spot pause | 1.1 s head start |
| Vision | 125° cone, 115 studs (50 in blackouts), needs line of sight |
| Hearing | Walk 15, sprint 58 → 92, walls ×0.55 |
| Losing you | 3 s out of sight, then searches for 26 s |
| States | Patrol, Suspicious, Investigate, Spot, Chase, Lost, Search, Return, Kill |

**The world:**
- Built per server from a random seed, around 2,200 parts in 6–7 s. Everything interactive is placed on reachable floor.
- Wallpaper zones, faulty lights, stains, drag marks, tally marks, stencilled sector codes (like `F-03`).
- 45–50 small scenes: abandoned offices, a camp, chair towers, a table set for four, a TV hissing at an empty chair.
- Collectibles from `ReplicatedStorage.Level0.Lore`: notes, survey logs, photos, tapes, odd objects, records.
- Service rooms: Break Room, Conference Room, Mailroom, Locker Bay, Records, copy room, PA desk, janitor's closet, phone cubicle.
- Rare rooms: Long Hall, Loop Hall, Cathedral, Red Room, Shifting Room, Upside-Down office, Pool Room, Room 0.
- Also: The Room That Remembers, and an optional blackout annex (`Level0DeadLetter`).

**After each blackout the building changes** (`Level0Shifts`): props turn, water moves, the red-coat chair gets
closer, maze walls change, and short walls appear around each player. Changes happen while a fade has every screen
fully black, so the room you're in can look different when the lights return. No wall lands within 14 studs of a
player. During a chase there is no fade, so changes stay far away and out of sight.

**Owner requirement:** keep the walls that shift near players, and never let a change show outside the fade. These
walls were removed once during a repair pass and had to be restored.

**Controls added:** **M** frees the mouse. M or the on-screen button locks it again (`Level0MouseUnlock`).

**Disabled scripts that must stay off unless the owner decides otherwise:** `Workspace.Exit Door.DoorLeaf.Panel.Script`
(teleports to an outside game), `Workspace.Part.Script` (extras-level door to ???), and
`Workspace.Next Level Teleporter.Script` (bypasses the exit and lives data). Don't delete them without approval.

**Test status at v166 (Studio, 2026-11-23):**
- Eight forced blackouts with Scrap frozen: closest wall 15 studs, no clipping, no items inside walls, and exits, memo
  and key all reachable. Nothing moved on screen except a wall clock's hands.
- Forced chase: no fade and no new walls near the player.
- Observer leaves when approached. Echo event fires. Private PA displays when triggered directly.
- iPhone 17 Pro simulator: the timer no longer overlaps the touch buttons in portrait or landscape.

**Horror systems:** hallucinations, low-sanity episodes, phantom zones, mimics, false teammates, the Observer,
PA events, time skips, the VHS camera breaking up near Scrap.

**Scripts:**
- Server: `Level0Director`, `Level0World`, `Level0Shifts`, `Level0Atmosphere`, `Level0Discovery`, `Level0DeadLetter`, `ScrapMonsterAI`, `MimicService`, `LivesService`, `FlashlightService`, `WalkSpeedHandler`.
- Client: `VHSCamera`, `Level0Client`, `Level0Journal`, `Level0Objective`, `Level0Ambience`, `Level0Episodes`, `Level0Surveillance`, `Level0RoomPerception`, `Level0Observer`, `Hallucinations`, `PhantomZones`, `FlashlightController`, `SprintController`, `ScrapMonsterClient`, `Level0MouseUnlock`.

**Saved data:** DataStore `Level0Journal_v1` (journal discoveries).

---

### Level 1: The Market

**Purpose:** a false sense of safety, then a story trap. Level 0 asks you to escape; Level 1 makes you trust
someone first. All details `[REPORT]`, as of v54.

**Story phases (shared by the whole server):**
1. **Start:** MustacheSheepp0 welcomes you. Everything is "free... for you".
2. **MetHost:** the Sad noob warns you the host is evil.
3. **Warned → Confronting:** "Not long. Not long at all." Lights black out for everyone.
4. **Confronted:** a glowing note says "walk to the vending machine".
5. **NoteRead:** a cold spotlight falls on the machine.
6. **Cutscene (about 21 s):** the host transforms and eats the noob; the machine swallows the players.
7. **Chase (about 1 min):** first person through the plumbing tunnel to the door, then on to Level ???.

**The market:**
- Stocked aisles, drink fridges, 11 openable freezers, registers that print receipts, 6 pushable carts, shopping baskets.
- Security room behind a keycard (hidden in one of 5 spots, revealed by receipts), with 8 camera feeds and a night log.
- Break room, maintenance area with Breaker C, department signs, ads that turn sinister.
- 18 documents and a DISCOVERIES counter (resets each session).
- EXIT doors past self-checkout that loop you back to aisle 1. **The real way out is the vending machine.**

**Random events:** register ringing up nobody, power failure, cart in odd places, falling products, freezer
knocking, breathing announcement, motionless host, very rare **Aisle 13**. Personal: footsteps, whispers, phantom beeps.

**Lives:** carried from Level 0 (8 if missing). If everyone is out, 8 lives return after 12 s and the story continues.

**Scripts:** `StoryDirector`, `StoryClient`, `Story.Creature`, `Story.Chase`, `VHSCamera`, `IntroScreen`,
`LivesService`, `LivesClient`. All editable market text is in `ReplicatedStorage.Market.Data`.

**Not built yet:** bigger architecture pass, conveyor belts, picking products off shelves, a journal screen, NPC
walking and talk animations, first-person body, saved discoveries.

---

### Level ???

Place `15940098142`. **Not inspected.** It receives lives from Level 1 but doesn't use them. Before writing for it,
open it in Studio and add what's there to these notes.

---

## 6. How levels connect (technical rules)

### What each teleport sends today

| From → to | TeleportData | Server type |
|---|---|---|
| Hall → room | `{kind="party", partyId, intent="create"/"join"}` | Reserved |
| Room → hall | `{kind="return", notice}` | Public |
| Room → Level 0 | `{fromLobby=true, partyId, callsign}` | Reserved |
| Level 0 → Level 1 | `{fromLevel=0, lives={["userId"]=n}}` | **Public (see section 1)** |
| Level 1 → ??? | Includes lives | Private `[REPORT]` |

The party ID and callsign are lost at Level 0's exit.

### Proposed standard for every future teleport `[IDEA]`

```lua
{
	v = 1,                    -- format version
	from = "level0",          -- where they came from
	partyId = "abc123",       -- nil if not in a party
	callsign = "KESTREL-07",  -- shown in the HUD, on tapes, in PA lines
	lives = { ["12345"] = 6 },
}
```

### Rules for every level

1. **Keep crews together.** Call `ReserveServer` once per transfer and reuse the same code on retries.
2. **Never trust TeleportData.** It passes through the client. Check types and clamp lives to 0–8, defaulting to 8.
3. **Handle direct joins.** A player can arrive with no TeleportData. The level must still work.
4. **Handle failed teleports.** Retry up to 3 times, then put the player back in a playable state with a message.
5. **Keep the server in charge** of state, rewards, doors, progress and lives. Validate every remote.
6. **Keep personal horror on the client.** Hallucinations must never affect doors, codes, objectives or items.
7. **Be fair.** The monster never gets a player's exact position. World changes happen out of sight or while every screen is black.
8. **Test hooks stay Studio-only.**
9. **Save, don't publish,** until you decide to publish.

---

## 7. Style guide

### Tone

- Liminal and quiet first, frightening second. Wrongness beats gore.
- Bureaucratic deadpan: memos and PA lines treat impossible things as routine.
  Example: *"The hum in the dispatch hall is within acceptable limits. Do not report the hum."*
- Notes teach real survival mechanics. Clues should be true unless clearly marked as a hallucination.
- Every level should introduce **one new lie**: Level 0's is the door, Level 1's is the friendly host.

### Writing formats

| Type | Format |
|---|---|
| PA in levels | ALL CAPS, with `[static]` and cut-offs: `ALL STAFF. ALL STAFF. ALL S-` |
| PA at Site-0 | Calm sentence case |
| Reports | `INCIDENT REPORT 2291`, `WORK ORDER 0417`, `Survey Log 01` |
| Terminal files | `memo_0412.txt`, `chatlog_17.log`, `incident_2291.rpt` |
| Chat logs | `<dana> did you go east` |
| Sectors | Letter-number: `C-07` |
| Levels | `LEVEL 0`, `LEVEL ???` |
| Crews | `CALLSIGN-00`, like `KESTREL-07` |
| Camera labels | `CAM 04` with a location: `LEVEL 0 / SECTOR C-04` |

### The VHS look (shared by all levels)

Film grain, scanlines, soft vignette, blinking REC, SP, date, clock, running timecode, red/cyan colour bleed,
tracking slips. Decorative monitors use the same look with **no black borders**.

| Asset | ID / value |
|---|---|
| Grain | `rbxassetid://133071901810248` |
| Static | `rbxassetid://111170376588693` |
| Readout font | Inconsolata Bold |
| Level 0 wallpaper | `rbxassetid://9457505111` |
| Level 0 carpet | `rbxassetid://1192119235` |
| Level 0 ceiling | `rbxassetid://451274317` |

### Site-0 UI

**Fonts:** Inconsolata (terminals), Michroma (titles), Titillium Web (name tags), Special Elite (typed documents).

| Colour | RGB | Used for |
|---|---|---|
| Background | 5, 13, 11 | Screens |
| Panel | 10, 25, 20 | Panels and buttons |
| Line | 40, 96, 74 | Borders |
| Text | 178, 255, 208 | Main text |
| Dim | 100, 160, 130 | Labels |
| Amber | 255, 196, 92 | Headings, warnings |
| Gold | 255, 214, 102 | Leader |
| Green | 118, 255, 152 | Ready |
| Red | 255, 88, 76 | Danger, not ready |

### Lighting reference

| Setting | Dispatch Hall | Level 0 |
|---|---|---|
| ClockTime | 14 | 12.2 |
| Brightness | 0.5 | 1 |
| Ambient | 46, 47, 48 | 88, 80, 58 |
| Exposure | 0 | -0.28 |
| Bloom (intensity / size / threshold) | 0.45 / 20 / 2.4 | 0.45 / 26 / 1.15 |
| Atmosphere density / haze | 0 / 0 | 0.24 / 1.8 |

Site-0 is cool and clinical. Level 0 is warm and yellow. Give each new level its own colour identity.
**Check lighting in Play mode**, because Edit mode doesn't show local lights accurately.

### Lobby sound IDs (`ReplicatedStorage.Lobby.Sounds`)

| Sound | ID | Sound | ID |
|---|---|---|---|
| Beep | 9114650491 | Static | 81486637394198 |
| Typing | 9116157899 | Boom | 9125668055 |
| Chime | 3083215641 | PowerDown | 9119856673 |
| Klaxon | 9118805558 | Click | 9125609743 |
| MachineRoom | 9112825488 | Flicker | 6958305526 |
| AirHum | 9125446564 | Whisper | 2643071410 |
| Buzz | 8865081402 | Knock | 9114141413 |

---

## 8. Checklist for a new level

**Design**
- [ ] One-line identity and its **one new lie**
- [ ] Colour identity that differs from neighbouring levels
- [ ] How players enter and how they leave
- [ ] Core loop and target run time
- [ ] Threat rules: what it senses, how to escape it, how it stays fair

**Story**
- [ ] At least 3 recurring motifs from section 3
- [ ] One clue pointing back and one pointing forward
- [ ] No contradiction with sections 3 and 4
- [ ] New names, dates and entities added to these notes

**Connection**
- [ ] Reads and validates TeleportData
- [ ] Works when joined directly
- [ ] Carries lives in and out
- [ ] Keeps the crew in one reserved server
- [ ] Retries failed teleports
- [ ] Lobby `Config.Destinations` updated
- [ ] Previous level's documents still describe this level correctly

**Consistency**
- [ ] VHS camera, lives HUD, spectating, TAPE ENDED
- [ ] Almond water present, or its absence is a deliberate story beat
- [ ] First-person camera and a mouse unlock
- [ ] Mobile buttons for every action
- [ ] Reduced Effects respected

**Testing**
- [ ] Full solo run with clean logs
- [ ] Two-player run
- [ ] Phone layout
- [ ] Real teleport in and out on a live server

### Copy this for each new level

```markdown
### Level X: Name
Place ID:
Purpose:
The one new lie:
Colour identity:
Enter from / exit to:
Core loop:
Target run time:
Threats and their rules:
Key rooms:
Characters:
Clues pointing back:
Clues pointing forward:
Motifs used:
Lives / game-over rule:
Scripts:
Test hooks:
Not built yet:
Not tested:
```

---

## 9. Testing tools

**Lobby**
- `workspace` attribute `LobbyDebugMode = "WaitingRoom"`, set before Play: runs room mode.
- `LobbySkipIntro = true`: skips the intro in Studio.
- Player attribute `WikiTestFresh = true`, set on the server during a playtest: the archive answers as a brand-new player.
- `LobbyDebugTeleport = true` on the server during a room playtest: makes the launch teleport real.
- `ServerStorage.LobbyDebug` (Studio only): `addBot`, `botReady`, `botLeave`, `botLeader`, `rejoin`, `state`, `listings`.
- **Remove debug attributes before saving.**

**Level 0** (attributes on `ReplicatedStorage.Level0` during a playtest unless noted)
- `SetSanity`, `SetElapsed`, `ForceBlackout`, `DebugHallucination`, `ForceEvent` (PA, Silence, Wave, TimeSkip, Observer), `ForceMimic`, `ForceWorldSeed`.
- `ForceAllAnomalies`: set in Edit before Play, remove afterwards.
- Local player: `PhantomTest`, `ForceEpisode`.
- Monster: `AIDisabled`, plus any Scrap config key as an attribute.

**Level 1**
- `ReplicatedStorage.Story` attribute `DebugPhase`: `MetHost`, `Warned`, `Confronting`, `Confronted`, `NoteRead`, `Cutscene`, `Chase`.
- `ReplicatedStorage.Market:SetAttribute("DebugEvent", "MissingAisle")` from the server, with any event name.

---

## 10. Still open

**Must be tested before release**
- Hall ↔ room teleports on a live server, with two accounts
- Level 0 → Level 1 arrival on a live server
- Two real players in every place
- Real phones and tablets
- A full Level 0 escape on the current build, and a long run with the live monster
- A visual check of Level 0's shifting walls and all nineteen rooms (Studio captures showed no 3D world on 2026-11-23)
- Level 0 gamepad and physical touch prompts

**Known issues**
- Studio holds Level 0 near 15 FPS while its window is unfocused, even with shadows and effects off. This isn't a game
  problem: the real Roblox client runs about 60–120 FPS.
- Level 1's mouse/camera lock may still need the same unlock Level 0 has.
- Gamepads can use Lobby prompts but can't navigate the on-monitor menus.
- HD Admin logged a phone input error in Level 0 (`InputHandler`, line 147).
- 8 leftover monsters still roam outside Level 1's gate. They can't get in.

**Security**
- Studio has a plugin called "Animation Spoofer / Animation Stealer | Version 0.3 Obfuscated" that throws
  `loadstring` errors. Obfuscated plugins are a common way backdoors get into games. Uninstall it and check all
  four places for scripts you don't recognise before publishing.

**Before publishing**
- If Team Create Collaborative Editing is on, check View → Drafts and commit.
- Publish **every place** that changed. Levels connect, so mixed old and new versions can break the route.

## Lobby visual pass, 2026-11-23 (saved as place v109, not published)

- Furniture, CRTs, desks, ceiling panels and the creature now use `MeshPart.TextureID`. Their SurfaceAppearance rendered pale gray on these Blender meshes, so normal and roughness maps are not in use on them.
- New Blender models in `PropKit.Details`: `ObservationFrame`, `FacilityMapFrame`, `DispatchFloorGuide`. Each observation `Beacon` has a new `Housing`.
- Observation glass is now dark translucent SmoothPlastic, which removed the moving glare. Chamber key lights are at 1.2. `WindowTransom` is hidden.
- Facility map was redrawn as a floor plan using the existing room labels. The floor label is `DispatchFloorLabel`.
- Freshly uploaded images can take 10+ minutes to appear on meshes. Until then they render pale gray even though `PreloadAsync` reports success.
- Still to confirm: beige desk/CRT maps (`122897805565506`, `124631597350518`), and the walnut frame, map frame and green floor guide colors.
- Tested in Play: real intro with head turn, terminal open and Step Away, walking afterward.

### Update after texture retest, 2026-11-23

- Desks and CRTs use the working beige maps `91232120188349` and `114929775236020`. The later `122897805565506` and `124631597350518` uploads never appeared on meshes during testing.
- `ObservationFrame`, `DispatchFloorGuide`, `FacilityMapFrame` and the beacon `Housing` parts use solid colors and Roblox materials because their baked maps stayed pale after 25 minutes. Each keeps its map ID in the `BakedTexture` attribute, so it can be restored later by copying that value to `TextureID`.
- This supersedes the "still to confirm" line above.

## Level 0 visual overhaul, 2026-11-23 (saved, not published)

- Recovery point: place version 168 ("Checkpoint before Level 0 visual overhaul").
- ForgeGUI was not spent. Balance is 10 credits. Images on this account have no original export (`ORIGINAL_EXPORT_REQUIRED`), and a 3D model costs 80.
- Blender source: `Exports/Level0`. MaterialVariants `L0Wallpaper` and `L0Carpet` replace 10,169 Texture objects on the map.
- `workspace.Level0Visuals` holds the ceiling T-grid, fixture housings and baseboards. All are no-collide and no-query.
- New `ServerScriptService.Level0Surfaces` converts wallpaper, carpet and ceiling on rooms built at runtime.
- Small visual edits: `Dressing` (tints, light colors), `Level0Shifts` (copies the wall material), `Anomalies` (Shifting Room tint).
- Ceiling lights' invisible PointLight carriers moved from y 12.9 to y 24.4, range 34, brightness 1.96. Original height is in the `OriginalLightY` attribute.
- Tested in Play: world build, walking, a real blackout and maze shift, no new script errors.
- Not tested: real FPS, mobile, lower graphics settings. Added about 4,300 no-collide meshes. Shift walls have no baseboards.
- Not done: decoration and prop remodel.
- Existing console errors: sound `1664205910` lacks permission, mesh `8211433480` is archived.

### VOLUMIKA in Level 0, 2026-11-23 (saved, not published)

- `Workspace.VOLUMIKA` is the owner's VOLUMIKA 1.0.0 install. Its script matched the downloaded file and only creates client-side particles.
- Fog: Tint 0.105/0.098/0.07, ZFar 170, resolution 5x10.
- Lighting: Exposure -0.66, Ambient 66/62/45, OutdoorAmbient 74/70/52, Atmosphere density 0.19 and haze 1.05, Contrast 0.2, Saturation -0.03, Bloom 0.38.
- Tested in Play: fog runs, goes dark in a real blackout, lighting recovers, walking works, no VOLUMIKA or Level 0 errors.
- Not tested: real FPS, phones, lower graphics settings. To turn the fog off, set `Workspace.VOLUMIKA.Settings` attribute `Enabled` to false.

## Level 0 entities, work in progress, 2026-11-23 (NOT playtested, do not publish yet)

- Design: Black Wanderer (tall black figure, normal/tall/room sizes), Smiler (same black design, wall entity at low sanity), Mimic Wanderer (StarterCharacter, zombie movement, absorb kill).
- Blender source: `Exports/Entities`. Prefabs and face rig: `ReplicatedStorage.Level0Entities`.
- New scripts: `ServerScriptService.Level0BlackWanderer`, `StarterPlayerScripts.Level0EntityClient`. Patched: `Hallucinations` (3D WallSmile, unlock at sanity 25 for 12 s), `MimicService` (wander, 12 s follow rule, absorb).
- Wanderer roll: passive 38, vanish 28, angel 20, hostile 14. Passive has a 30% scare when approached.
- Hum audio `126716121470722` was still in Roblox review when installed.
- Studio test hook: `ServerStorage.Level0EntityDebug:Invoke(kind, size)` exists in Studio Play only.
- Blocked: Studio Play start hung and the Assistant plugin failed to load in Play. Restart Studio, then test all behaviors.
- Not started: doors, decorations, secret-room models.

### Level 0 entity playtest, 2026-11-23 (saved, not published)

- Passed in Studio Play: Black Wanderer model and tall size, weeping angel (still and silent while watched, moves and hums unseen), vanish on look-away, hostile kill, mimic wander, follow rule (hostile after about 11 s), absorb kill costing one life, Smiler spawn through the debug hook with its smile opening.
- Not confirmed: Smiler appearing naturally (none in a 56 s hold at low sanity), passive 30% scare roll, room-size peek, hum audio approval, FPS, phones, multiplayer.
- Not started: doors, decorations, secret-room models.

### Level 0 doors, decorations and secret rooms, 2026-11-23 (saved, not published)

- 23 Blender models in `Exports/Level0Props`, uploaded as one kit (`117075051877853`), stored in `ServerStorage.Level0PropKit`, sharing one palette texture.
- `PropKit` keeps the original parts for collision and prompts and adds a visible `BlenderSkin`. Screens, signs, glows and clock hands stay visible.
- New `Level0DoorSkins` puts the door model on every `Leaf` door, including rare and secret rooms (59 in the tested world).
- Tested in Play: skins spawned, locker hide and exit, a secret-room door teleport, no new errors.
- Not checked one by one: every rare room's interior. Not tested: FPS, phones, multiplayer.
- Desks, CRTs, filing cabinets, boxes and office chairs keep their earlier models. Terminals keep theirs.

### Level 0 owner panel and Wanderer animation, 2026-11-23 (saved, not published)

- `ServerScriptService.Level0OwnerPanel` gives a control panel only to UserId 441304703 and re-checks that ID on every command. Open with F2 or the OWNER button.
- Controls: all Wanderer behaviors and sizes, mimic spawn and attack, 30 hallucinations (only me or everyone), blackout, power, motor, PA, Silence, Wave, TimeSkip, Observer, sanity episode, sanity, extra life, freeze Scrap.
- `Level0Entities.Rig` now animates the Black Wanderer: walk, idle, hostile reach, jumpscare lunge, and a new frozen pose after each weeping-angel teleport.
- Tested in Studio: F2, real button click, Hostile chase and lunge. Not tested: a second account being denied, every individual button, a live server.

### Black Wanderer stuck fix, 2026-11-23 (saved, not published)

- Passive: within range it rolls the 30% scare, otherwise fades out. Disappearing: leaves on look-away or when approached. Weeping angel: leaves when it catches an unwatched player. All time out after about 40-60 s.
- Room size is now 24 studs tall with feet on the floor. Peeking bends the spine instead of tilting the whole body.
- Tested in Play: passive and disappearing approach, disappearing look-away, angel catch-up, upright placement. The 30% scare roll itself was not observed.

### Owner panel redesign, 2026-11-23 (saved, not published)

- The owner panel is now the "Field Operations Console": Site-0 header, Clearance 5 badge, sidebar (Entities, Hallucinations, Facility, Personnel), cards, segmented size/deploy/target controls, color-coded buttons, a status log and a UTC clock.
- It can be dragged by its header, scales with screen size, frees the mouse while open, and opens with F2 or the SITE-0 OPS button. Same server commands and owner check as before.
- Tested in Studio: F2, page switching, a real click firing an event (Observer). Not tested: phone layout, live server.

### Director tools and Asylum Ward, 2026-11-23 (saved, not published)

- New Director page in the owner console: pick a target (all others, one player, or yourself), send to the Asylum Ward or release, jumpscare, phantom room, sanity episode, 12 targeted hallucinations, and 6 audio loops.
- Your tools: become the Black Wanderer, tall Wanderer or Scrap, invisibility (also hides you from monsters through the Hidden attribute), morph touch scares or kills, player tracking through walls (only you see it).
- Asylum Ward: Blender kit `99771831135710` (`Exports/Asylum`), built at (9000, 300, 0) the first time it's used. It has a surgical chair, flickering lamp, barred windows, cabinets, radiator, cart and bed. Players return automatically after 75 s or by the door.
- Phantom rooms already existed for sanity 75+. They now also open at sanity 30 or below.
- Tested in Studio: asylum send and return, Wanderer and Scrap morphs, invisibility, targeted music, knock, phantom room, jumpscare, bad-target rejection. Not tested: real other players as targets, live servers.

### Phantom maze, 2026-11-23 (saved, not published)

- New `StarterPlayerScripts.Level0PhantomMaze` (client only). Sequence: about 3 s headache (blur, throb, desaturation, head roll/bob, heartbeat and rumble), then the camera snaps level and the surrounding real hallways (about 100x100 studs, 12-stud grid) become a maze of fake walls that can be walked through. About 22% of nearby real walls turn invisible but still block. There is a 35% chance of being boxed in. Lasts 26-40 s, then a blur flash restores everything.
- Natural trigger: sanity 45 or below, after 90 s, 9% every 20 s, 4-minute cooldown, not while hidden, in a phantom room, in an episode or near Scrap. Owner console: Director > Phantom maze. Test attribute: `PhantomMazeTest`.
- Original phantom rooms are unchanged.
- Tested in Play: headache, maze build (18-30 fake walls, 2-3 hidden real walls), walking through a fake wall, ending and restoring. The boxed-in variant (35% roll) did not come up during testing.
- Update: the phantom maze now covers the whole map from the affected player's view (about 3,500 fake walls on a 16-stud grid, built in chunks during the headache, revealed at the snap). About 22% of real walls across the map turn invisible along with their signs, writing and baseboards. Baseboards are added to fake walls only within 90 studs. Worst frame in Studio was about 80-100 ms at the reveal, hidden by the blur.
- Owner console: Hallucinations page has a "Phantom maze" button (only me or everyone), and the Director page has it per target.
- Tested: whole-map build, boxed-in variant, signs hidden and restored, full restore at the end. Not tested on phones or weak PCs.
- Asylum Ward music: original 96 s loop `138887479528178` (source `Exports/Asylum/AsylumWard.wav`, script `scratchpad/asylum_music.py`, made in Blender's Python). It has a detuned, wobbling music-box lullaby that winds down every third pass, a semitone-beating drone, heart-monitor beeps with skipped beats, a ticking clock, dissonant low clusters with reversed swells, a cold reverb and tape hiss. Plays from the ward lamp (heard within about 90 studs). The air hum and whispers were turned down under it. The audio was still in Roblox review when installed.

## Level 0: Weeping Rooms, the tree, zombie mimics, fixes, 2026-11-24 (saved as v206, not published)

- **Lockers fixed.** When a locker bank moved after a blackout, the door mesh was moved twice and ended up away from its locker. Locker door meshes now ride with the model, and `PropKit.follow` (swinging doors) re-aligns after the move finishes. The see-through effect while hiding now applies to the visible door mesh.
- **Asylum fixed.** Chair, radiator, bed, cart and cabinets now collide on their real shapes (PreciseConvexDecomposition on `ServerStorage.Level0AsylumKit`). The small invisible boxes were removed, so you can't walk through the chair back, the footrest or the radiator anymore.
- **Mimic animation (R6 zombie).** Keyframed in Blender on an R6 rig (`Exports/Entities/MimicZombieAnims.blend`, script `scratchpad/blender_mimic_anims.py`) and baked to `ReplicatedStorage.Level0Entities.MimicZombieAnims`. There are five clips: Shamble (hunched, dragging right leg, one arm raised limp, head lolling), Idle (sway plus a neck twitch), Stare (still, head cocked, used while watched), Rush (both arms out, deep lean) and Grab (absorb lunge). `StarterPlayerScripts.Level0MimicAnimator` plays them on each client through Motor6D.Transform. The server only sets the mimic's `Mood` attribute. The old Roblox walk/idle tracks and the server-side lurch were removed.
- **Weeping angel** now teleports along a PathfindingService route to its target, so it rounds corners instead of getting pinned on walls. It tries shorter jumps if the full one would be seen, and slips to an unseen spot near you if it has had no route for about 6 tries.
- **Weeping Rooms** (`StarterPlayerScripts.Level0WeepingRooms`, client only, 30 s). Every wall slot within about 4 rooms of you (16-stud grid) reshuffles about 0.3 s after it leaves your camera view and stays frozen while on screen. Shifted-in walls are solid for you, and only you see them (the server sees 0). Real walls that vanish still block. It never seals your cell (always 2 ways out), the area follows you as you walk, and everything restores at the end. On-screen: "WEEPING ROOMS / the walls move when you look away" plus a countdown. Natural trigger: every 120-210 s, 20% chance, one random player, 6-minute per-player cooldown. Test attribute `WeepingRoomsTest`, stop with `WeepingRoomsStop`.
- **The tree** (`ServerScriptService.Level0RareEvents` + `StarterPlayerScripts.Level0XmasRoom`). Every 5 minutes, each walking player has a 2% chance (`XmasChance` attribute) to fall through the floor into a dark room at (-9000, 300, 0). In it, a Blender Christmas tree (kit `127710427082463`, `ServerStorage.Level0XmasKit`, `Exports/XmasRoom`) slowly turns, sometimes stopping or turning back. Its four Neon bulb strings chase, and every light occasionally dies. Music is an original detuned music-box waltz, `123127028600773` (`Exports/XmasRoom/XmasRoomMusic.wav`, still in Roblox audio review when installed). You wake back where you fell after 60 s, or by the door ("Wake up").
- **Map and asset randomization.** The Loop Hall (infinite corridor) is now in every server. Each server rolls a layout (`LayoutVariant` attribute): standard 50%, shifted 30% or labyrinth 20%, meaning 10%, 18% or 26% of the junction walls start up (route checks unchanged). 60% of servers also roll a prop colour theme (`AssetTheme` = varied): lockers, doors, chairs, tables, vending, cooler, mattress and cones.
- **Owner console.** Hallucinations page: "Weeping rooms" (only me / everyone). Director page: THE TREE (Noclip target / Wake target) and WEEPING ROOMS (Start / Stop on target).
- **Tested in Studio Play:** locker alignment (22/22 after the move test), Weeping Rooms (101 shifts in 30 s, wall collision, the server seeing none, clean restore), tree noclip and return with spin, lights and music loading, the mimic shamble, rush and absorb, and the angel routing 54 → 29 → caught once unwatched.
- **Not tested:** two real players, phones, FPS, the 2% roll happening on its own, the music after moderation.
- **Pre-existing, not from this work:** `[Level0] No walking route from SpawnLocation to exit A` shows on standard layouts too.
