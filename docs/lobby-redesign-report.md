# Site-0 lobby redesign — development report

Place: **Lobby** (placeId 15911671174). Saved to Team Create as **version 57**. **Not published** — players
get it when you publish. If Team Create Collaborative Editing is on, check View → Drafts and commit first.

## What was built

**Dispatch hall** (`Workspace.Site0Lobby`) — an abandoned Backrooms research facility:
- Arrival corridor: elevator you "arrive" from, lockers, bench, UV decontamination arches, signage, camera.
- Dispatch hall: central dispatch island (4 terminals, 4-sided expedition board), 2 wall terminals,
  observation window into **Specimen Chamber 0-A** (a sealed piece of Level 0), security station with live
  camera monitors, research corner, facility map, posters, warning signs, sealed keycard doors, beacons,
  filing cabinets, almond water cooler, scattered papers, "days without an incident: 0".
- Records archive side room.

**Intro** (first join only, about 20 s, skippable with the button / Space / Enter / gamepad A): specimen chamber
(something is standing in it), incident monitors, dispatch hall with a PA call, arrivals shot with your name and
"Status: expendable", then the title card. Only you see it; arriving back from a room skips it.

**Terminals** — walk up and use the prompt; the camera glides to the monitor and the interface is drawn on the
monitor itself (SurfaceGui on the screen part). Exit with LOG OFF on the monitor, the on-screen STEP AWAY button,
Backspace / gamepad B, or a walking key.
- Dispatch terminals: Active expeditions (party browser), Form new expedition, Level dossiers (each with a VHS
  feed of the level), Incident archive (6 lore files). Idle screens show live expedition counts.
- Party consoles (rooms): crew list with LEADER / READY / NOT READY, destination, crew limit, access,
  READY / START / ABORT / LEAVE, leader tools per member (make leader, remove).

**Observation rooms** (`Workspace.ObservationRoom`, one per party in its own server): 12-monitor camera wall,
3 party consoles, physical departure console (READY for members, START / ABORT for the leader), briefing table,
party display over the transfer door (callsign, destination, crew, ready count, countdown), room sign with room
number + callsign, crew name tags over heads (leader gold, ready green, not ready red), beacons, PA.

**Decorative camera feeds** (`ReplicatedStorage.Lobby.VHSFeed`): Level 0's camcorder look (grain, scanlines,
REC / SP, camera label, location, clock, timecode, red/cyan bleed, tracking slips) **without black borders**.
Little scenes of Level 0 halls, the chamber, Level 1's shop floor and facility corridors; static, NO SIGNAL and
cracked monitors; now and then a figure crosses the shot. Decoration only: not connected to real cameras,
players, locations or Level 0's camera system.

**Atmosphere**: hum and machine-room ambience, flickering tubes, power dips, distant knocks, blinking camera LEDs,
spinning beacons, keycard readers that deny access, facility PA lines (same for everyone in a server), and
departure announcements from other servers ("Expedition KESTREL-07 has entered LEVEL 0").

## Gate system — removed (not hidden or moved)
Deleted: `Workspace.TeleportHub` (5 gates + HubScript), `Workspace.LeaveRoomPart`,
`ReplicatedStorage.LeaveGuiEvent`, `ReplicatedStorage.TransitionEvent`,
`StarterCharacterScripts.LeaveButtonScript`, `StarterCharacterScripts.TransitionScript`, `StarterGui.MainGui`.
The old yellow spawn room, outdoor scenery and old lights are archived (disabled) in
`ServerStorage › Archived old lobby (pre-redesign)`. Kept: the loading screen and the ambient music.

## How party isolation works
Every party gets its **own reserved server** of the lobby place (`TeleportService:ReserveServer`). When the
place starts as a reserved server (private server id set, no owner) it runs in **Room** mode: it keeps the
observation room and removes the hall. Parties never share a server.

Cross-server discovery uses MemoryStore: a listing per party (refreshed by its room every 8 s, expires after
45 s if the room dies) and a record keyed by the room's private server id. Reserved-server access codes never
leave the servers; clients only see party ids. Departures go out over MessagingService.

## Creating and joining
- **Form**: destination (only Level 0 is open; Level 1 and ??? are listed as locked with the reason — they're
  reached through Level 0), crew limit 1–8, access OPEN / FRIENDS / CLOSED. The server validates, reserves a
  room, writes the record and listing, then transfers you as leader. A busy lock and 8 s cooldown stop duplicates.
- **Browser**: callsign, leader, crew x/max, destination, status. JOIN only when allowed; otherwise FULL,
  DEPARTING, CLOSED, FRIENDS ONLY or REMOVED. The server re-reads the listing before the teleport, and the room
  re-checks on arrival (full, kicked, already departed) and sends late arrivals back with a message.
- **Rejoin**: disconnect from a room and the hall offers "SIGNAL LOST — REJOIN" for 5 minutes.
- **Leave**: confirmation, then back to the dispatch hall with a message. Disconnects are cleaned up; empty rooms
  close and disappear from the browser. A player is only ever in one party (one server).

## Leader permissions (server-checked)
Destination (resets everyone's READY), crew limit (never below the current crew), access, start, abort,
remove a member (they can't come back), hand leadership to someone. If the leader leaves or disconnects, the
longest-standing member becomes leader; the creator gets 30 s to arrive before anyone else is promoted.
Members: READY / NOT READY, leave, view everything.

## Ready check and launch
START only works when every member is READY (the leader shows LEADER). A 10 s countdown runs on the HUD banner,
party display and consoles, with a PA call, klaxon and beeps; room lights go red and beacons spin. It cancels if
someone un-readies, leaves, disconnects or arrives, or the leader aborts. At zero the server re-checks (leader
present, all ready, destination open, not already launching), locks the party, plays the transfer-door sequence,
reserves a Level 0 server and teleports the crew together (retries reuse the same server). If the teleport
fails, the room goes back to waiting with a message.

## Testing
Studio playtests, one client:
- Hall: intro start to finish, skip, hand-back; terminal camera and on-monitor clicks; form (locked destination,
  invalid size, cooldown, real ReserveServer + MemoryStore listing showing in the browser and board); join
  checks (missing party, bad payloads); rate limiting; camera feeds; board; chamber figure; lighting.
- Room (Studio room mode with simulated crew members): admission as leader, ready / un-ready, START refused
  until all ready, countdown, abort by leader / un-ready / disconnect, launch sequence, kick, promote, leader
  leaves → longest-standing member promoted, non-members blocked, crew-limit / access / destination checks,
  departure console button, HUD leave dialog.
- **Real launch teleport, room → Level 0, worked** from Studio (arrived in Level 0, its world built).

Not tested here:
- The hall ↔ room teleports themselves: Studio can't host reserved servers, so in Studio they are simulated.
  First real check is after publishing — form a party on one account and join it from another.
- Several real players at once (rules were tested with simulated members).
- A real phone or tablet. Built for touch (tap prompts, STEP AWAY / READY / START / LEAVE buttons, scaled HUD,
  closer terminal camera on touch screens) but not tried on a device.

## Known issues / not done
- Gamepads can use prompts but can't navigate the on-monitor menus (mouse / touch only).
- A reply to a HUD button also appears on an open terminal (harmless).
- `Workspace.StreamingEnabled` is now off in the lobby place (small place; every screen must exist on clients).

## Studio test hooks
- `workspace` attribute `LobbyDebugMode = "WaitingRoom"` (set before Play) → room mode with a test party.
- `LobbySkipIntro = true` (Studio only) → skip the intro.
- During a room-mode playtest, server-side `workspace` attribute `LobbyDebugTeleport = true` → real launch teleport.
- `ServerStorage.LobbyDebug` (Studio only, created at runtime): `addBot`, `botReady`, `botLeave`, `botLeader`,
  `rejoin`, `state`, `listings`.
- `ServerStorage.LobbyEditorTools.BuildKit`: the editor-only builder used for the facility pieces.

## Scripts
`ServerScriptService.LobbyServer`, `StarterPlayerScripts.LobbyClient`, `ReplicatedFirst.TransferArrival`,
`ReplicatedStorage.Lobby` (Config, UI, Terminals, Displays, Ambience, Intro, VHSFeed, Sounds,
Remotes.Action / Remotes.Update).
