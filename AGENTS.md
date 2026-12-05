# AGENTS.md: ZloxRooms

Read this first, then `CODEX-BRIEF.md` (the task), then `docs/`.

## What this is
ZloxRooms is a Roblox co-op horror game set in **Site-0**, a Backrooms research facility. Universe 5501944696.

| Folder | Place | Place id | Role |
|---|---|---|---|
| `Lobby/` | Lobby: Dispatch Hall ("[Revamp] The ZloxRooms") | 15911671174 | form crews, terminals, wiki, deploy |
| `Level0/` | Level 0: The Building Remembers | 15911693431 | 12-20 min survival escape |
| `Level1/` | Level 1: The Market | 15911804376 | story trap in a supermarket |
| `FreeRoam/` | Free Roam: Free Run Unlimited | 70651096295101 | endless seeded Backrooms, up to 8 |
| (not exported) | Level ??? | 15940098142 | after Level 1, not inspected |

Folders mirror the Studio explorer: `<Place>/<Service>/<Instance path>`.
`.server.luau` = Script, `.client.luau` = LocalScript, `.luau` = ModuleScript. `_2`, `_3` = same-named siblings.

## The repo is a snapshot, Studio is the truth
- This repo was exported from Studio on 2026-12-04. Editing files here does **not** change the game.
- Models, maps, parts, lighting, UI layouts, sounds and attributes are **not** in this repo. Only scripts are.
- To see or change the world (graphics, hallways, clipping, models) you need the **Roblox Studio MCP** connected, with the place open in Studio. Write script changes into Studio (e.g. `ScriptEditorService:UpdateSourceAsync`), then re-export here.
- Folders named `Backup_*`, `*Unused*`, `*Archive*`, `*old*`, `V18_RemovedJunk` are dead code. Don't treat them as live.

## Rules (from the owner; do not break)
1. **Every asset is made in Blender at high fidelity** (bevels, real UVs, PBR maps at 1024, modeled fixtures). No primitive-part graybox in the final game. The benchmark is the Level 0 key art ("ZloxRooms - Level 0.png", a Cycles scene: 0.6 m ceiling tiles, T-rail grid, modeled troffers, broadloom carpet).
2. **Validate every visual change with screenshots** (Edit and Play), compared to the key art. Report the gaps honestly.
3. **Keep the lore.** Site-0 canon is in `docs/LOBBY_CANON_LORE_BIBLE.md`. Its open mysteries (03:14, Incident 0-117, CAM 09, headcounts, the hum, Aisle 13) must **stay unanswered**. Add hints, never answers.
4. **Never save or publish a place unless the owner asks.** Leave the save to them.
5. **Never write to production DataStores or MemoryStores** for testing. Use Studio fakes (`LobbyDebugTeleport`, `LobbyDebugExpedition` workspace attributes).
6. Keep changes small and reviewable per place; say what you changed and what you did not verify.
7. Performance budget: phones play this. Count parts, lights and meshes per area; keep shadows and volumetrics near the player.

## Shared numbers
Movement: walk 12, sprint 24, stamina 10 s, refill 9 s. Crew max 8. Lives max 8 (carried Level 0 to Level 1).
Lighting: `Future` technology is required; Level 0 brightness 3.89, exposure -0.52.

## Data and teleports
- Party listings: MemoryStore sorted map `Site0Parties_v1` (Lobby).
- Rejoin record: MemoryStore hash map `Site0Expeditions_v1`, key = userId, `{placeId, code, callsign, dest, seed, partyId}`, TTL 7200 s. Written at launch, cleared by Free Roam END SESSION.
- Teleports: Hall to Room (reserved), Room to Level 0 / Free Roam (reserved, `{fromLobby, partyId, callsign, seed}`), Level 0 to Level 1 (`{fromLevel=0, lives}`), Free Roam END SESSION to Lobby.

## Where things live
- Lobby: `ReplicatedStorage/Lobby/{Config,Terminals,UI,Intro,Wiki,Displays,VHSFeed,Ambience}.luau`, `ServerScriptService/LobbyServer.server.luau`, `StarterPlayerScripts/LobbyClient.client.luau`.
- Level 0: `ServerScriptService/Level0Director.server.luau`, `Level0Atmosphere`, `ScrapMonsterAI`, `LivesService`, `Level0World` modules, `Level0OwnerPanel`.
- Level 1: `ServerScriptService/StoryDirector.server.luau`, `Story.Creature`, `Story.Chase`, `VHSCamera`, `ReplicatedStorage/Market/Data`.
- Free Roam: `ReplicatedStorage/FreeRun/{Maze,Hash,Config,Lore,Symbols}.luau`, `ServerScriptService/FreeRun/{Builder,Dressing,Director,Tests}.luau`, `FreeRunServer.server.luau`, `StarterPlayerScripts/FreeRunClient.client.luau`. Run `Tests.all()` in the Edit command bar.
- Docs: `docs/` (level notes, lore bible, reports). Visual map of the whole game: `docs/ZloxRooms-BrainMap.html` (open in a browser).
