# Codex brief: ZloxRooms full quality pass

Read `AGENTS.md` first. Its rules win over anything here.

## The ask (owner's words)
> "look over the game at high effort ... to improve everything, things like graphics, the hallways, the mapping, design and errors with models and clipping, basically a redo but better or using existing and editing"

So: a **quality pass over all four places**. Keep what works, edit and rebuild what doesn't. Reuse existing Blender kits before modeling new ones. The bar is the Level 0 key art, not "good for Roblox".

## Setup you need
1. Roblox Studio open with the place you are working on (place ids in `AGENTS.md`).
2. The **Roblox Studio MCP** connected to Codex, so you can read the Explorer, run Luau in Edit and Play, and take screenshots. Without it you can only review scripts.
3. Blender 5.3 (headless works: `blender -b --python script.py`) for new or fixed assets. Existing build scripts and exports live on the owner's PC (`Downloads/ZloxRooms/Exports`, `Downloads/i-x20/FreeRunBlender`); ask the owner for paths you need.

## How to work
1. **Audit first, change second.** For each place, before editing anything, produce `audit/<Place>.md` with:
   - screenshots (Edit and Play) of each main area, compared to the key art;
   - a ranked list of problems, each with where it is (instance path or script:line) and a concrete fix;
   - clipping/model errors found by script (overlapping parts, props inside walls, floating props, missing collision, z-fighting coplanar faces, bad pivots, unanchored decor);
   - part, mesh, light and script counts per area (performance baseline).
2. Send the audit to the owner. Then fix in priority order, one area at a time, with before/after screenshots.
3. Never save or publish; the owner saves.

## Per place

### Lobby (Dispatch Hall)
- Check: hall lighting and materials vs the Site-0 PBR set, terminal readability, expedition board, specimen chamber, observation room.
- Known: Free Roam is its own menu section (keep it separate from Dispatch). The rejoin banner was never verified on screen.
- Known bug: Level 1 shows two descriptions in the lobby.

### Level 0 (The Building Remembers)
- The benchmark place. Hallway wallpaper, carpet, ceiling grid and troffers must match the key art: 0.6 m tiles, T-rail grid, modeled troffers with acrylic lenses, broadloom carpet, believable light falloff (not flat yellow).
- Check every area: Maintenance, Weeping Rooms, holiday tree room, Asylum Ward, Break Room, Weeping Angel route, secret rooms (Skylight Court, Empty Office).
- Known bugs: Level 0 sends crews to a **public** Level 1 server, and party id/callsign are lost at the exit (fix the teleport to a reserved server carrying `{partyId, callsign, lives}`). No way back to the Dispatch Hall.
- Owner/debug tools exist (Owner Panel, `Level0EntityDebug`, `ForceBlackout`); use them for testing, don't ship debug attributes.

### Level 1 (The Market)
- Check the supermarket: aisles, freezers, registers, carts, security room, break room, plumbing-tunnel chase. Many props are older and lower fidelity than Level 0.
- `ServerStorage/Level1Unused` and `Backup_V17_*` are dead; don't fix them, consider listing them for removal.
- Not built yet (owner's backlog, propose but don't start without asking): conveyor, shelf pickup, journal, NPC walking, saved discoveries.

### Free Roam (Free Run Unlimited)
- Generator: `Maze.luau` makes 16x16-cell chunks (12-stud cells); `Builder.luau` places kit modules. Sectors (hub, storage, utilities, filtration, maintenance, residential, service, maze wing) should feel distinct and appear suddenly.
- Open gaps from `docs/FreeRun-Report.md`: vignettes (teddy, shoe) repeat in mirrored pairs along long halls; hot spots under fixtures; cool-grade sectors unscreenshotted; wall caps flat and bright.
- Not verified yet: multi-client (2 and 4 players), mobile FPS, live Lobby to Free Roam teleport and rejoin.
- Keep `Tests.all()` at 0 problems after any generator change.

## Cross-cutting
- **Movement differs per place**: unify to the shared numbers in `AGENTS.md`.
- **Clipping and model errors**: write one reusable Studio audit script (overlaps, props in walls, floating, missing collision, z-fighting) and run it in every place.
- **Hallways and mapping**: Level 0 and Free Roam should share one hallway language (proportions, trims, fixtures) so the world feels like one building.
- **Lore**: environmental storytelling only (notes, CRT logs, camera feeds, signage). Never answer the open mysteries.

## Deliverables
1. `audit/<Place>.md` for all four places, with screenshots.
2. Fixes in Studio, each with before/after screenshots and a one-line note of what changed.
3. Re-exported scripts in this repo after changes, with a short changelog.
4. An honest list of what you could not verify.
