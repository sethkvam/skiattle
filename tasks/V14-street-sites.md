# V14: Export safe street detail sites for Seattle

State: open
Status: blocked
Lane: City map
Needs: V3
Branch: -

## Task

Generate data only. Start from the footprints and terrain used by pipeline/30_buildings.py
and 50_export_engine.py. Audit available road and entrance data before assuming coverage.
Export stable cell-keyed facade anchors, orientation, slope and clearance for V7. Exclude
intersections, gates, door approaches, paths, water and unsupported slopes. Skip ambiguous
sites and count reasons. Preserve authored landmarks and the Central Library entrance.
No run changes, terrain edits, props or new collision.

Give each site a stable building, wall and roof reference where available. Export usable
wall spans, projection clearance, roof elevation and supported setback area. Mark unavailable
fields explicitly. A building spanning tiles must retain one owner for each roof feature.

## Touches

Seattle pipeline placement module, export manifest, fixtures and a small overlay in pipeline/90_preview.py.

## Done when

- [ ] Test a shared roof across cells, a stepped roof, an unsupported corner and a narrow sidewalk. Reject only the affected detail and report why.
- [ ] Synthetic corner, steep grade, missing data, doorway and tile-boundary cases reject unsafe sites and yield no duplicates. Repeated and reordered input gives identical output.
- [ ] Show James Street, a residential street, a dense junction and a park with accepted and rejected sites. Report coverage, bytes, build time and data provenance.
- [ ] Document schema, coordinate units, ownership and fallback for V7. Compare course, collision and terrain outputs before and after.

## Comments

### 2026-12-12

Filed from the [V3 rollout plan](../docs/V3-ROLLOUT.md). Follow its checks for this slice.
