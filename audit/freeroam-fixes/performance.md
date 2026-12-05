# Free Roam desktop performance

The 120-frame hub sample took 34.5 ms at the median, up from 16.7 ms. Its 95th percentile was nearly unchanged at 36.5 ms. Enabled lights fell from 460 to 104 (77%), while reported client memory rose by 361 MB (16%). This pass establishes a reduction in active lights and geometry. It does not establish a frame-rate or memory improvement.

## Hub with 25 chunks loaded

One desktop Studio Play client, Free Roam seed 1847. Counts cover the streamed FreeRunWorld. Frame intervals are in milliseconds, and lower is better. Memory is total reported client memory, with no per-asset breakdown.

| Metric | Baseline | Quality pass |
|---|---:|---:|
| Parts | 34,240 | 29,317 |
| MeshParts | 27,490 | 22,761 |
| Potential shadow casters | 5,604 | 5,520 |
| Light instances | 1,544 | 1,393 |
| Enabled lights | 460 | 104 |
| Shadow lights | 3 | 4 |
| Client memory (MB) | 2,293 | 2,654 |
| Median frame (ms) | 16.7 | 34.5 |
| 95th percentile frame (ms) | 36.8 | 36.5 |

## Area samples after travel

Both builds used 40 rendered frames per area camera. Both are short post-travel observations subject to chunk streaming and texture loading. The chunk counts show the full streamed set at capture. Parts, meshes, casters and lights refer to the target chunk. All quality-pass rows report zero camera-position error. A dash indicates a missing baseline timing.

| Camera | Loaded chunks | Parts / MeshParts / casters | Enabled / total / shadow lights | Baseline p50 / p95 (ms) | Quality p50 / p95 (ms) | Quality memory (MB) |
|---|---:|---:|---:|---:|---:|---:|
| hub | 25 | 900 / 672 / 183 | 53 / 69 / 3 | 16.7 / 17.6 | 35.9 / 39.3 | 2657 |
| station | 25 | 900 / 672 / 183 | 65 / 69 / 4 | 16.7 / 18.2 | 35.0 / 36.9 | 2604 |
| backrooms | 34 | 1226 / 948 / 225 | 40 / 61 / 3 | 16.5 / 19.6 | 35.4 / 37.0 | 2717 |
| portal | 25 | 1226 / 948 / 225 | 45 / 61 / 3 | 16.6 / 18.8 | 33.6 / 35.2 | 2665 |
| maintenance | 32 | 1115 / 863 / 227 | 38 / 41 / 3 | 17.2 / 28.7 | 33.6 / 36.1 | 2574 |
| storage | 31 | 799 / 619 / 282 | 26 / 35 / 3 | 16.9 / 104.5 | 33.7 / 164.6 | 2726 |
| residential | 29 | 1556 / 1146 / 706 | 36 / 55 / 2 | 18.4 / 75.1 | 33.5 / 81.1 | 2883 |
| sealed-door | 25 | 1556 / 1146 / 706 | 51 / 55 / 3 | 16.6 / 19.4 | 34.2 / 35.9 | 2687 |
| service | 35 | 1040 / 822 / 184 | 0 / 50 / 0 | 16.6 / 18.1 | 35.6 / 99.1 | 2646 |
| utilities | 25 | 1072 / 844 / 217 | 35 / 37 / 2 | 16.8 / 18.1 | 66.5 / 68.9 | 2594 |
| filtration | 25 | 793 / 606 / 251 | 46 / 46 / 2 | 17.3 / 58.9 | 66.7 / 193.9 | 2680 |
| maze | 25 | 1150 / 915 / 201 | 24 / 41 / 2 | 18.8 / 58.0 | 66.7 / 269.8 | 2661 |
| table-detail | 25 | 900 / 672 / 183 | 62 / 69 / 4 | 17.4 / 93.5 | 66.8 / 379.6 | 2489 |
| crt-detail | 30 | 1040 / 822 / 184 | 47 / 50 / 3 | 20.5 / 91.4 | 66.7 / 68.4 | 2440 |
| bed-inspect | 25 | 1556 / 1146 / 706 | 52 / 55 / 4 | — | 66.9 / 328.0 | 2458 |
| maze-turn | 25 | 1150 / 915 / 201 | 24 / 41 / 2 | — | 67.0 / 564.2 | 2553 |

The early service sample caught zero enabled lights out of 50. The later service photography recapture is a separate observation and carries no replacement timing in this dataset. Storage's p95 rose from 104.5 to 164.6 ms. The maze-turn sample reached 564.2 ms at p95, with no matching baseline. These arrival spikes warrant a separate streaming test.

The measurements do not distinguish CPU, GPU, asset loading or desktop frame pacing. Compare repeated 120-frame captures after streaming settles at the same camera, viewport, graphics settings and foreground state. Mobile frame timing and co-op performance remain unverified.

[Quality-pass samples](play-samples.json) · [Baseline samples](../freeroam/baseline.json) · [Original audit and methods](../FreeRoam.md)

## Hub rechecks

After streaming settled, three more 120-frame samples at the same hub camera measured 66.7, 66.5 and 66.7 ms median with the twelve desktop volumetric beams on, off and back on. Median render CPU time stayed between 32.4 and 33.0 ms. The GPU timer returned zero during those samples. Switching the beams off did not recover the lost frames in this session. Later in the same run, reported client memory fell to 1,973 MB. Session age and streaming affect these totals.

A fresh Play session with the final pipe clearance repair had 25 chunks, 29,317 parts, 22,761 meshes, 110 enabled lights, three shadow lights, a 36.3 ms median and 39.4 ms p95 across 120 frames. Reported memory was 3,274 MB. The earlier completed samples above measured the kit before the half-stud pipe adjustment. It changes placement only. The cause of the slower median is **not verified**. [Hub recheck data](hub-rechecks.json)
