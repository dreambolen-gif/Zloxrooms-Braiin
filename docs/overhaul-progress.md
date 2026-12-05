# Backrooms Level 0 overhaul — development summary

Place: **Level 0** (placeId 15911693431). Saved to Team Create (last save: version 79). **Not published** —
players get it when you publish. Every script I changed has an untouched copy in
`ServerStorage › Backup (before overhaul)`.

## Monster AI — rewritten (`ServerScriptService.ScrapMonsterAI`, tuning in `ReplicatedStorage.ScrapMonster.Config`)
Before: it always knew every player's exact position and teleported closer when far away, so escape was impossible.
Now it has to find you:
- **Vision**: 125° cone, 115 studs (50 in blackouts; a lit flashlight in the dark is noticed further, never instantly),
  line of sight, awareness that builds over ~1 s (faster when close / sprinting, slower if you stand still).
  Half-noticed → it stops and turns toward you (Suspicious). Fully noticed → scream pause (1.1 s head start) → Chase.
- **Hearing**: walking 15 studs, sprinting 58 → 92 (gets louder the longer you sprint), walls ×0.55, it only
  learns a rough position (±25%). Terminals, lockers, doors, pickups and ringing phones also make noise.
- **Losing you**: out of sight for **3 s** → Lost (growls) → Search. While unseen it only heads for your last
  seen spot + a short guess along your heading — never your real position.
- **Search/lurk**: sweeps 6 spots around the area in several directions, preferring around-corner spots,
  pauses and listens (head scans), sometimes stands still for a long time or changes its mind, then Return → Patrol.
- States (model attribute `State`): Patrol, Suspicious, Investigate, Spot, Chase, Lost, Search, Return, Kill.
- Speeds: patrol 8.5, investigate 12/15, search 10.5, chase 17.5 → 20.5 (sprint 24 escapes, walk 12 doesn't).
- Keeps pressure fairly: after ~80 s without contact it reappears somewhere unseen 120–200 studs from the group
  (never on anyone); blackouts make it creep closer and listen harder. Lone players are picked more often.
- Hiding in a locker works unless it watched you get in.

## Eight lives (`ServerScriptService.LivesService`)
8 lives per player, server-owned, one deduction per character (double kills ignored), manual respawn, spectate
teammates at 0 (Q/E or on-screen arrows), "TAPE ENDED" → whole level restarts after 12 s when everyone is out.
Lives survive leaving/rejoining the same server. Rewards: +1 life per 3 escapes (max 1 per 3 min), +1 for 5 finds
in a run, +1 for all 3 objectives, +1 spare tape in the maintenance room. HUD: LIVES meter under SANITY.
Lives are passed to Level 1 as `TeleportData.lives` (verified arriving in Level 1; Level 1 doesn't read it yet).

## Level 0 world (`ServerScriptService.Level0World` + modules PropKit / Placement / Dressing / Vignettes / Interactables / Anomalies)
Built once per server from a random seed (same for everyone in the server, different every server), ~2–2.5k parts in ~7 s.
The original map is only re-tinted, never moved.
- Wallpaper zones (faded / aged / sickly green), light colour/brightness zones, ~5% dead tubes, ~5% faulty tubes
  (stutter / pulse / nearly dead, each buzzing at its own pitch).
- Ceiling vents, missing / hanging / stained tiles; carpet stains & wet patches, drag marks; water streaks,
  peeling wallpaper, tallies, handprints, arrows, warnings; stencilled sector codes (e.g. "F-03"); pillars.
- ~45–50 scenes: abandoned offices with terminals, a camp, chairs facing the wall, chair towers, a TV hissing at an
  empty chair, a dinner table set for four, ladder into a missing tile, barricade, teddy facing the wall, tiny door,
  fallen light, tripod camera recording a wall, vending machine, cones, wet-floor sign, umbrella, boxes, etc.
- Terminals (6+): per-server files incl. maintenance code, sector hints to real rooms, conversations, reports,
  level references; text corrupts at low sanity; at 0 sanity a terminal may only say hello.
- 13–16 collectibles (notes, survey logs, photos, cassettes, odd objects) from 28 lore entries; shared with
  teammates within 40 studs; journal saved across sessions (DataStore `Level0Journal_v1`, merged).
- Lockers (hide), 2 phones that ring (the monster hears them too), 10 clocks that disagree.
- **Rare rooms** behind doors on Level 0 walls (annex at y = 600): Long Hall (closet that's 300 studs deep),
  Loop Hall (zig-zag corridor that seamlessly loops you 3–5 times), Cathedral (220-stud walls), Red Room,
  Shifting Room (rearranges between visits), Upside-Down office (rare), Pool Room (very rare), Maintenance room
  (keypad; code on terminals / phone; supplies, spare tape, a board listing this server's anomalies by sector),
  Room 0 (opens only for whoever carries the brass key). Plus locked decoy doors. Rooms eject you after a few minutes.
- Secret exits: **skipped as requested**; the existing extras-level door was not touched.

## Horror systems
- **Hallucinations** (`StarterPlayerScripts.Hallucinations`, extended): +14 kinds — wall smiles (only after 60 s
  continuously at 0 sanity; stop once back above 20), smile clusters, faces in walls/ceiling, distant silhouettes,
  figures crossing doorways, something right behind you, a chair that appears behind you, doors on walls (sometimes
  too high), wall colour shifts, lights dying toward you, FOV swim, sounds from empty rooms (phone, typing, music box,
  static), **false teammates** (your friends' names, subtly wrong). Weighted, per-kind cooldowns, no back-to-back
  repeats, never during chases / reading / hiding / right after respawn; a rare "subtle" tier before sanity drops.
- **Phantom zones** (`StarterPlayerScripts.PhantomZones`): client-only doorway appears when shared sanity ≥ 75;
  walking in takes only you to a locally built place (corridor of doors / office where every screen shows your
  name); the doorway back or 90 s returns you to the exact spot. Server map never changes.
- **Mimics** (`ServerScriptService.MimicService`): server entity, StarterCharacter clone wearing a real player's
  name (yours if alone), freezes when its target looks at it, closes in over ~45 s, grins and rushes (21 speed)
  when close. Two people looking at it expose it. Despawns if its target or the copied player leaves. First after
  4 min, then rare; 1 at a time (2 with 4+ players).
- **Atmosphere** (`ServerScriptService.Level0Atmosphere`, `StarterPlayerScripts.Level0Ambience`): PA announcements,
  level-wide Silence / Wave of dying lights / Time Skip events (false teammates likelier during them), reverb by
  room size, distant knocks/pipes/footsteps (some repeat exactly), loop-hall logic, teammate name tags.

## Controls & UI
- Flashlight (`FlashlightService` + `FlashlightController`): F / gamepad Y / touch LIGHT; teammates see your beam;
  your beam aims with the camera and stutters near the monster.
- Mobile: RUN (hold to run, tap to toggle), LIGHT (shows ON/OFF), JOURNAL — arranged around the jump button
  (`ReplicatedStorage.Level0.TouchLayout`). Touch-only devices drop ceiling-light shadows for performance.
- Journal (J / Select / JOURNAL button), objectives (3 per run), terminal & phone screens, keypad, locker view
  (`StarterPlayerScripts.Level0Journal`); notices/lives/spectate/game over (`Level0Client`).

## Fixes & cleanup
- Disabled legacy duplicate sprint (`Workspace.SprintScript`) and old flashlight scripts/button (kept, disabled).
- `WalkSpeedHandler` remote now only accepts valid speeds.
- `Glitches` overlay: 10 server loops per player → one client script (same look, no network spam).
- `LocalFootsteps`: no duplicate sound groups on respawn, no stuck footstep loop after dying mid-walk.

## Tested (Studio playtests)
Monster: vision → suspicious → spot → chase → kill; loses target at 3.1 s and searches; hearing → investigate →
search; sprint velocity reaches the server. Lives: 8 → 0, double kill ignored, respawn, spectate, game over,
restart. Flashlight replication. World build (several seeds), portals in/out, loop hall, keypad, lockers,
terminals, discoveries/journal/objectives, phantom zone in/out, mimic spawn/follow/attack/life loss, wall smile
unlock and rendering, exit → real teleport into Level 1 with lives in TeleportData. No script errors in logs.

## Not verified / known issues
- Multiplayer with several real clients and real touch devices were not testable from here (single-client
  playtests only). Run Studio's multi-client test (Test → Clients) and a phone test before publishing.
- If Team Create **Collaborative Editing** is on, check View → Drafts and commit before publishing.
- Pre-existing asset warnings (not from this work): StarterCharacter chest gear uses archived assets
  8211433480 / 8232826735; the "Snow" footstep sound 1664205910 is private.
- Other players see someone in a phantom zone vanish for up to 90 s (they're far away on their own screen).

## Testing hooks (attributes on `ReplicatedStorage.Level0` during a playtest unless noted)
`SetSanity`, `SetElapsed`, `ForceBlackout`, `DebugHallucination` (e.g. "WallSmile"), `ForceEvent`
(PA / Silence / Wave / TimeSkip), `ForceMimic`, `ForceWorldSeed`; `ForceAllAnomalies` (set in edit mode before Play,
remove afterwards); local player attribute `PhantomTest`; monster `AIDisabled`, and any monster Config key as an
attribute overrides it.
