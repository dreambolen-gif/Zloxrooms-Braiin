# The ZloxRooms: Lobby Canon Lore Bible

**Read this before adding any wiki text, clue, archive record or Level 1 foreshadowing.**
It controls what the Facility Archive may say. The full story reference is
[ZloxRooms-level-notes.md](ZloxRooms-level-notes.md), section 3.

**Last updated:** 2026-11-23, Lobby version 71.

## 1. Rules

1. Use only what exists in the game or in approved project documents.
2. Mark every article `confirmed`, `reported` or `theory`.
3. Never answer a mystery in a wiki page. Theory pages ask the question and stop.
4. The recommendations in the level notes, section 4, are **not canon** until the owner picks them.
5. Keep sealed text in `ServerStorage.LobbyWikiData`. Never put it in ReplicatedStorage.
6. When canon changes on purpose, update this file, the wiki and the change log together.

| Status | Meaning |
|---|---|
| `confirmed` | Present in the game's content or systems. |
| `reported` | Stated by in-world reports or build reports, not checked first-hand. |
| `theory` | An open question. Shown in-game as UNVERIFIED. |
| `atmospheric` | Flavor text such as PA lines and posters. Not evidence of fact. |

## 2. Source quality for this version

- **Lobby:** read directly from the open place.
- **Level 0:** taken from the level notes, which were read from the live place on 2026-11-23. Level 0 was closed
  in Studio while the wiki was written, so article wording was not re-checked against its scripts.
- **Level 1:** build reports only, as of version 54. Treat every Level 1 fact as `reported`.
- **Level ???:** not inspected. The wiki says nothing about it.

## 3. Established canon

**World.** Site-0 is the Backrooms Research Division facility. The Dispatch Wing is on Sublevel 4. Crews form at
dispatch, wait in sealed observation rooms and transfer through one-way doors. Field researchers are officially
expendable. Specimen Chamber 0-A is a sealed piece of Level 0 behind glass in the hall.

**Incident 0-117, 03:14, all clocks.** The chamber hum rose eleven decibels and the lights turned yellow. Fourteen
researchers smelled damp carpet. The chamber was then empty, and the fourteen were on the camera feeds, walking a
hallway the facility does not have. Camera 09 recorded a figure approaching and was removed from rotation.

**Level 0.** Find the maintenance code, throw the main breaker, identify the real EXIT, run the 30 second motor and
leave. The building changes during blackouts.

**Level 1 (`reported`).** Crews report an abandoned market. Level 0's older files call it concrete storage with
running water. **The records deliberately stay unreconciled until the owner decides.**

**Entities.** Scrap, mimics, wall smiles, the Observer, the red-coat chair, the specimen figure, and Level 1's
transformed host (sealed).

## 4. Open mysteries: do not resolve

- Who or what is the fifteenth in the 14, 14, 15 headcount?
- How do 03:12:47 and 03:14 connect?
- Who are Async Holdings?
- What happened to K. Lindh and A. Voss? Are they Kei and Ash?
- Are M. Okafor and R. Okafor related?
- What is Level ???, and is it the "!" entry in `levels_index.txt`?

## 5. Wiki article map (26 articles)

Unlocks read the player's real Level 0 journal (DataStore `Level0Journal_v1`, key `u_<userId>`). The Lobby only reads it.

| Category | Article | ID | Status | Unlock |
|---|---|---|---|---|
| Start Here | Using the Dispatch Hall | `start_hall` | confirmed | Open |
| Start Here | Forming and Joining a Crew | `start_crew` | confirmed | Open |
| Start Here | Ready Check and Departure | `start_ready` | confirmed | Open |
| Facility | Site-0 | `fac_site0` | confirmed | Open |
| Levels | Level 0: The Building Remembers | `lvl_0` | confirmed | Open |
| Levels | levels_index.txt | `lvl_index` | reported | Open |
| Locations | Specimen Chamber 0-A | `loc_chamber` | confirmed | Open |
| Locations | Level 0 Service Rooms | `loc_service` | confirmed | Open |
| Locations | The Three EXIT Doors | `loc_exit` | confirmed | 3 discoveries |
| Locations | Rooms That Should Not Fit | `loc_rare` | reported | 5 discoveries |
| Locations | Room 0 | `loc_room0` | confirmed | Brass key (`o4`) |
| Entities | Scrap | `ent_scrap` | confirmed | Open |
| Entities | Mimics | `ent_mimic` | confirmed | Open |
| Entities | The Observer | `ent_observer` | reported | Open |
| Entities | The Red-Coat Chair | `ent_chair` | reported | 2 discoveries |
| Equipment | Field Survival Notes | `eq_survival` | confirmed | Open |
| Anomalies | Blackouts and the Shifting Building | `an_blackout` | confirmed | Open |
| Anomalies | Sanity and Hallucinations | `an_sanity` | confirmed | Open |
| Historical | Incident 0-117 | `rec_incident` | confirmed | Open |
| Historical | Camera 09 | `rec_cam09` | confirmed | Open |
| Historical | Visitor Sign-In Sheet | `rec_signin` | confirmed | 4 discoveries |
| Historical | 03:12:47 | `rec_time` | confirmed | 8 discoveries |
| Theories | Open Question: The Headcount | `th_fourteen` | theory | Open |
| Theories | Open Question: Async Holdings | `th_async` | theory | 4 discoveries |
| Level 1 File | Level 1: Beyond the Exit | `l1_public` | reported | Open |
| Level 1 File | The Host | `l1_host` | reported | Sealed until Level 1 saves discoveries |

The **Discoveries** tab lists every gated article and the player's progress.

## 6. Adding an article

Add one entry to `ServerStorage.LobbyWikiData`. No interface script needs editing.

```lua
{ id = "unique_id", title = "Title", category = "records", status = "reported", updated = "YYYY-MM-DD",
  spoiler = true, need = { found = 3 }, hint = "Recover 3 field documents in Level 0.",
  summary = "One line.", text = "Full article.", sources = { "Where this came from" }, related = { "other_id" } },
```

## 7. Canon change log

| Date | Build | Change | Reason |
|---|---|---|---|
| 2026-11-23 | Lobby v71 | Lore bible and 26 articles created. No new story facts added. | Lobby wiki directive |
| 2026-11-23 | Lobby v71 | The hall's warm light is described as coming from Chamber 0-A. | Presentation of existing canon: the chamber is a sealed piece of Level 0 with yellow light. |
