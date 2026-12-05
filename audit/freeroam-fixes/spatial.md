# Free Roam spatial audit after repairs

The same read-only audit scanned one generated chunk per area, all at seed 1847. The original and repaired runs use the same chunk coordinates. The Maze Wing now generates different rooms at its sampled coordinate. Coordinates below are in studs. [Audit script](../SpatialAudit.luau) · [Original path data](../freeroam/spatial-findings.json.gz) · [Repaired path data](spatial-findings.json.gz)

| Across nine chunks | Original | Repaired | Net change |
|---|---:|---:|---:|
| Walkable cell centers sampled | 1,978 | 1,978 | 0 |
| BaseParts | 11,542 | 9,651 | -1,891 |
| MeshParts | 9,507 | 7,435 | -2,072 |
| Visible potential shadow casters | 2,476 | 2,476 | 0 |
| Light instances | 484 | 435 | -49 |
| Enabled Edit lights | 484 | 435 | -49 |
| Enabled Edit lights with shadows | 99 | 99 | 0 |
| Scripts | 0 | 0 | 0 |
| Particle emitters | 0 | 0 | 0 |

## All finding categories

Counts represent audit records. One object can trigger multiple records. A positive change means more records in that category. The reusable audit uses oriented bounds for overlap and coplanar checks. A picture or collision query is needed to identify an actual visual or gameplay fault.

| Check | Original | Repaired | Net change |
|---|---:|---:|---:|
| Visible bounds penetrating more than 0.08 studs | 2,116 | 976 | -1,140 |
| Structural joints penetrating more than 0.08 studs | 2,001 | 2,185 | +184 |
| Overlapping coplanar bounding faces | 9,089 | 7,860 | -1,229 |
| Props without a support hit within 0.20 studs | 19 | 0 | -19 |
| Walkable cell centers without a floor hit | 0 | 0 | 0 |
| Named floor or wall without collision | 0 | 0 | 0 |
| Fully or nearly invisible collidable parts | 0 | 236 | +236 |
| Collidable props or fixtures | 2,381 | 1,099 | -1,282 |
| Unanchored assemblies | 0 | 0 | 0 |
| Pivots outside the measured bounds | 304 | 289 | -15 |
| Meshes with unequal axis scale | 2,119 | 1,761 | -358 |
| Debug attributes | 1 | 9 | +8 |
| Debug objects | 0 | 0 | 0 |

## Where the counts rose

- **Structural joints penetrating more than 0.08 studs** rose by 184. Largest increases by instance name were `Ceiling + Wall` (+133), `Wall + Wall` (+51).
- **Fully or nearly invisible collidable parts** rose by 236. Largest increases by instance name were `Collision_Mattress` (+59), `Collision_Head` (+59), `Collision_Foot` (+59), `Support_Pillow` (+59).
- **Debug attributes** recorded the same `Workspace.FreeRunDebugSeed` 9 times across the repaired reports, versus 1 in the original. Both runs found one unique attribute. The count here describes the explicit seed override during the audit.

## Nine areas

Each pair is original → repaired. The path archive includes every individual finding and the enabled lights’ positions, ranges and neighbor counts.

| Chunk | Area | Bounds overlaps | Structural joints | Coplanar pairs | Unsupported props | Invisible colliders |
|---|---|---:|---:|---:|---:|---:|
| `0:0` | hub | 47 → 38 | 210 → 210 | 927 → 813 | 0 → 0 | 0 → 0 |
| `-1:-1` | backrooms | 35 → 52 | 318 → 318 | 1,757 → 1,623 | 0 → 0 | 0 → 0 |
| `-4:-2` | maintenance | 746 → 119 | 279 → 279 | 804 → 624 | 0 → 0 | 0 → 0 |
| `0:6` | storage | 41 → 10 | 212 → 212 | 362 → 345 | 0 → 0 | 0 → 0 |
| `5:-5` | residential | 465 → 467 | 157 → 157 | 1,034 → 916 | 16 → 0 | 0 → 236 |
| `-1:0` | service | 35 → 14 | 233 → 233 | 1,442 → 1,294 | 3 → 0 | 0 → 0 |
| `-2:2` | utilities | 720 → 143 | 226 → 226 | 644 → 483 | 0 → 0 | 0 → 0 |
| `12:8` | filtration | 22 → 21 | 209 → 209 | 356 → 356 | 0 → 0 | 0 → 0 |
| `7:3` | maze | 5 → 112 | 157 → 341 | 1,763 → 1,406 | 0 → 0 | 0 → 0 |

All 184 additional shell joints were in the rebuilt Maze Wing. The new acoustic panels also meet the tops of walls, which the broad visible-overlap check counts. The generator’s separate placement test verifies each metric panel spans a single roof slab at the intended height.

The first repair left a pipe hanger running through a lamp in Maintenance. The joined meshes made the issue hard to distinguish from normal bounding-box contact. At chunk `-4:-2`, the second pipe moved from X −762.80 to −763.30 beside the fixture at (−762.00, 10.78, −354.00). Before and after this half-stud shift, Studio tested actual mesh edges against the other mesh’s triangles in both directions. Across 980 nearby pipe-fitting/body-or-lens pairs in nine chunks (88 distinct relative transforms), verified crossings fell from **134 to 0**. Counts are per mesh pair. One rod can cross both the body and the lens. [Reusable fixture audit](../FixtureClearance.luau) · [Before](before-edit-pipe-lens.jpg) · [After](edit-pipe-lens.jpg)

## Reproduce a finding

These are actual repaired Edit paths. Repeated names can be located by their recorded centers. In Play the equivalent area lives under `Workspace.FreeRunWorld.Chunks`.

| Check | Repaired path and measurement |
|---|---|
| Visible bounds penetrating more than 0.08 studs | `Workspace.ZRSpatialFixAudit.0:0.ThresholdSign @(0.00,10.80,162.00)` · `Workspace.ZRSpatialFixAudit.0:0.Wall @(0.00,11.00,162.00)` |
| Structural joints penetrating more than 0.08 studs | `Workspace.ZRSpatialFixAudit.0:0.Wall @(12.00,6.00,156.00)` · `Workspace.ZRSpatialFixAudit.0:0.Wall @(0.00,6.00,138.00)` |
| Overlapping coplanar bounding faces | `Workspace.ZRSpatialFixAudit.0:0.WallCap @(0.00,5.00,156.44)` · `Workspace.ZRSpatialFixAudit.0:0.Wall @(12.00,6.00,156.00)` |
| Fully or nearly invisible collidable parts | `Workspace.ZRSpatialFixAudit.5:-5.AsylumBed.Support_Pillow @(993.20,2.15,-958.00)` |
| Collidable props or fixtures | `Workspace.ZRSpatialFixAudit.0:0.L0Cone @(20.40,1.23,32.30)` |
| Pivots outside the measured bounds | `Workspace.ZRSpatialFixAudit.0:0.L0CeilingHole.Cable @(31.02,11.33,91.18)` · `(0.98,2.77,0.82)` |
| Meshes with unequal axis scale | `Workspace.ZRSpatialFixAudit.0:0.WallCap @(0.00,5.00,156.44)` · `(3.57,10.00,3.57)` |
| Debug attributes | `Workspace` · `FreeRunDebugSeed` |

## Pillow and limits

A separate Studio runtime support check hit all 59 of 59 ward-bear pillow supports. The measured gap was within 0.000001 studs. The bed uses an authored `TeddySupport` attachment and a queryable `Support_Pillow` proxy. [Bed dimensions](../../assets/FreeRoam/AsylumBed/placement.json) · [Ward close-up](comparisons/bed-inspect.jpg)

Each of the 59 beds has four invisible collision pieces. Together those account for all 236 invisible-collider flags in the nine sampled chunks. The support check uses up to five vertical rays per prop. Floor sampling covers walkable cell centers. Narrow gaps between the sample points are **not verified**. A pivot outside a component’s bounds can belong to the shared origin of an assembled prop. For the separate collision-geometry test, see the [200-chunk Studio results](generator.md).
