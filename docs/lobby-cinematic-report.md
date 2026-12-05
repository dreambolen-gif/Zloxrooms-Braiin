# Lobby cinematic graphics and wiki: development report

**Place:** Lobby `15911671174`. **Saved as version 71. Not published.** To undo everything, restore the version just
before 71 in Version History. Level 0 and Level 1 were not edited.

## Not verified

- **Real devices and frame rate.** Studio was unfocused and capped near 15 FPS, so its FPS means nothing here.
  Frame time showed no measurable cost from the shafts and dust (CPU 11.6 ms with them, 11.8 ms without; these
  readings are noisy). Check on a real PC and phone.
- **Live party teleports and two real players.** Studio can't host reserved servers. Crew rules were tested with a
  simulated member.
- **Physical touch and gamepad.** Gamepads still can't navigate the on-monitor menus, including the wiki.
- **Wiki wording against Level 0's scripts.** Level 0 closed in Studio partway through, so its articles come from the
  project notes.

## What is real and what is simulated

Roblox has no custom shaders or ray tracing for experiences, so none is claimed.

| Look | How it is built |
|---|---|
| Realistic light and shadow | `LightingStyle = Realistic`, 18 shadow-casting local lights |
| Volumetric shafts | Layered additive Beams (6 shafts, 42 beams), simulated |
| Dust | 4 small ParticleEmitters |
| Bounce light | Non-shadow PointLights |
| Materials | Roblox's built-in PBR materials, repainted to the cream, gray-green and tile palette |

No MaterialVariants, generated assets or ForgeGUI were used, and nothing was bought.

## What changed

- **Dispatch Hall:** Chamber 0-A's yellow light now streams through the observation window across the floor.
- **Arrival corridor:** a cold pool of light by the elevator, and a PARTY DIRECTORY sign readable from spawn.
- **Records Archive:** warm task light and two new working archive computers.
- **Waiting rooms:** carpet, recessed lighting and a vent casting a light shaft. Every party room is identical.
- **Quality tiers:** effects scale with graphics level and distance. **FX: FULL / LOW** is on the archive screen.
- **PA captions** now sit above the monitor while someone is using a computer.

## Facility Archive

26 articles in 11 categories, with search, back and forward, cross-links, and bigger text on phones. It's available
from the Records computers and as **FACILITY ARCHIVE** on the dispatch terminals. Sealed articles stay on the server
and unlock from the player's real Level 0 discoveries.

Canon is recorded in [LOBBY_CANON_LORE_BIBLE.md](LOBBY_CANON_LORE_BIBLE.md).

## Tests run in Play

| Test | Result |
|---|---|
| Open archive, browse, read article, search, exit | Passed; camera and controls restored |
| Typing in search doesn't close the terminal | Passed |
| Brand-new player: 8 sealed articles | No titles, text or search hits leaked |
| Forged and oversized wiki requests | Rejected |
| START refused while a member isn't ready | Passed |
| START with everyone ready, countdown, cancel on un-ready | Passed |
| Hall mode, room mode and full intro | Ran with no Lobby script errors |
| iPhone 17 Pro simulator, landscape | Archive readable after a text-size fix |

## Scripts and objects

- **New:** `ServerScriptService.LobbyWiki`, `ServerStorage.LobbyWikiData`, `ReplicatedStorage.Lobby.Wiki`,
  `StarterPlayerScripts.LobbyVisuals`, `ServerStorage.LobbyEditorTools.CinematicPass`,
  `Site0Lobby.Cinematic`, `ObservationRoom.Cinematic`, `RecordsArchive.ArchiveTerminal1` and `2`,
  `ArrivalCorridor.DirectorySign`.
- **Edited:** `Lobby.Terminals`, `Lobby.Ambience`, `LobbyClient`, Lighting settings, and the Lobby's surface colors,
  materials and fixture lights.

## Next

1. Play the Lobby on your real PC and phone and judge the look.
2. Decide whether to restart the app for ForgeGUI, for custom wall, carpet and CRT materials.
3. After publishing, test a party with two accounts.
