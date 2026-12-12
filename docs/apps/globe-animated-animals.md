# Tiko Globe: living 3D animals

Date: 2026-12-12  
Status: Proposed implementation plan; not implemented or device-qualified  
Owner: Tiko Globe / TIKO-155  
Target: existing native iOS/iPadOS Globe, iOS 18+  
Parent product spec: [globe.md](globe.md) · [renderer ADR](../adrs/2026-08-24-globe-renderer-and-offline-data.md)

## 1. Outcome and product direction

Replace eligible static animal illustrations on the actual Earth with recognizable, genuinely skinned 3D animals that stand, walk, hop, swim or fly in their appropriate discovery regions. A child spins or zooms the same Earth, taps a moving animal, immediately hears its localized name and sees a calm, rotatable 3D animal in the existing detail panel. No game rules, quests, predators attacking prey, feeding timers, currency or new account. No network dependency, paid generation or runtime game-engine dependency. Preserve the existing geography, modes, selection, name speech, accessibility and offline contract.

The animals are intentionally oversized educational markers, not literal geographical scale or live animal locations. Keep the globe clean. Whole Earth: recognizable animals, slow idle motion or static images when too small. Region/country: limited roaming and species-appropriate movement. Detail: one large animated animal, drag to rotate, optional simple play action when a validated clip exists; stop/replay controls and existing speech button. Sound is opt-in via existing settings and only if a verified, redistributable recording exists. Default detail does not autoplay sounds. No unrequested changes to land appearance or camera zoom range.

## 2. Current implementation (verified on development, 2026-12-12)

- App: `apps/globe/ios`; `Project.yml` generates TikoGlobe, TikoGlobeTests, TikoGlobeUITests. Minimum iOS 18.
- `Sources/GlobeRenderer.swift` + `GlobeShaders.metal`: purpose-built Metal/MTKView globe, country fills/borders, ocean and depth. This is NOT a RealityKit globe. The current view-projection matrix is `GlobeCamera.viewProjectionMatrix(aspect:)`; the existing surface has separate radii and selected country lift.
- `GlobeController`: chooses occurrences using importance bands, camera horizon, duplicate species suppression and screen-space collision; advances marker presence and projects selected occurrences each frame. `tap(at:viewSize:)` uses projected markers before country hit testing. Existing maximum candidate counts (70/140 for many modes) are not an animation budget.
- `GlobeView.drawMarkers(in:)`: existing Canvas image layer; keep this for all non-model animals, landmarks and the fallback. `GlobeDetailPanel.artwork` uses `GlobeMarkerImage` for entities. Preserve other modes.
- `GlobeContent.swift`: stable `GlobeEntity` and `GlobeOccurrence` IDs; occurrences, priorities, country IDs, region and review metadata. Authored animal packs in `packages/geography/content` include animals.json, country-animals.json and animal-districts.json. These are canonical for Tiko geography, not game spawn rules. The board documents earlier gaps in illustrations and facts; inspect current branch before changing any content gate. Do not equate asset approval with fact approval.
- `Project.yml` bundles geography/content and Media, and invokes `tools/geography/build-geography.mjs --check`. Add validated assets via XcodeGen, not generated xcodeproj.
- Existing device qualification TIKO-069 and content/editorial work TIKO-067 remain independent. Do not reopen or block Globe 1.0 release on this feature without Sil's decision.

## 3. Asset reuse and provenance

The existing Morrow-to-Arvik animated USDZ bridge demonstrates a real rig-export path (source game mesh, skeleton, skin weights, material and sampled motion), rather than generating new animal artwork. Its export and native playback are reference implementations for an agent with access. The game source is not a Tiko runtime dependency. Inventory current game source revisions, approved visual assets, species variants, rig quality, clips, rest transforms, joint hierarchies, textures, material support, model size, export quality and redistribution rights. A rig or a claimed species does not imply a usable exported clip. Use actual playback and pose evidence.

Start with an independently licensed, representative slice of 4–6 animals, including at least one quadruped and one non-quadruped if qualified assets exist. Suggested candidates: deer or fox, African elephant, giraffe or zebra, a bird and a whale/dolphin. Confirm actual species and clips; use a different approved animal if necessary. Later extend to 20–30 strong globally representative matches, then all qualified compatible species. Do not auto-match a generic animal to every subspecies or map a domestic species to a wild one. Keep Tiko's stable IDs and exact taxonomic names; ambiguous IDs go to an explicit review queue. Extinct/dinosaur assets are out of scope for modern wildlife.

**Publication gate:** Tiko Universe is public. Reuse permission for a private commercial game does not establish a license to publish its meshes, textures, animations or recordings in this public repo or the app. Before copying any bytes, obtain explicit owner approval for the intended license and verify upstream/generated assets' terms for both public-source distribution and app redistribution. Record per-asset source/version, creator, license, permitted redistribution, transformation and attribution; record a public-safe provenance manifest and keep private source details in approved internal channels. If permission is missing, use a small original/clearly licensed fixture for the spike and retain illustrations; do not commit private assets, private source files, credentials or signed download URLs. Do not download unknown internet assets. The agent may inspect the games locally without redistributing them.

Use a repeatable, version-pinned build-time export tool. A shared independent animal library is a sensible later cross-project home, not a prerequisite or a repo to create without approval. No duplication of game logic or manually edited generated artifacts. Export USDZ for RealityKit preview and an explicit, compact renderer-neutral mesh/rig/clip representation for Metal (or an existing proven export format such as GLB converted offline). Prefer one mesh/texture/skeleton per species plus named clips; avoid a complete duplicate mesh per clip when feasible. GLB is optional, not an iOS runtime requirement. Use a single canonical authored source and generated outputs. Preserve joint indices/normalized weights, inverse binds, correct winding, normals, textures, meters, forward/up axes, root motion and clip timing. Validate transforms, finite values, triangle/joint limits, texture limits, and clip frame samples. Record a checksum and deterministic export tool version. No heavy importer at every launch.

Suggested contract (illustrative keys, not a schema migration; map to existing entity IDs):

```json
{
  "schemaVersion": 1,
  "animals": [{
    "entityID": "<existing GlobeEntity.id>",
    "speciesID": "<stable shared asset id>",
    "assetVersion": "<pinned revision or digest>",
    "mesh": "models/<id>.bin",
    "preview": "models/<id>.usdz",
    "poster": "images/<id>.webp",
    "locomotion": "land",
    "metersPerUnit": 1,
    "boundsMeters": [1, 1, 1],
    "forwardAxis": "+Z",
    "clips": { "idle": "idle", "walk": "walk" },
    "strideMeters": 0.4,
    "provenanceID": "<approved asset record>"
  }]
}
```

Define real values from measured exports, not these placeholders. Add a versioned manifest and separate provenance record. Validate every referenced file and stable ID, exact species approval, unique mapping, compatible locomotion, clip duration/bounds, known axes and checksums. Missing or corrupt model never hides an otherwise eligible animal. If a valid model lacks an image, generate a licensed poster from it before changing existing image/content gating. Keep image fallback for accessibility, list/gallery, unsupported devices and all missing models.

## 4. Renderer integration

### 4.1 Real 3D on the globe

Extend the existing Metal draw path. Do not replace the globe renderer or place an independent full-screen RealityKit scene over the globe (it would need duplicated cameras, depth/occlusion and hit testing). Do not instantiate a RealityView per marker. Use the existing camera matrix and depth buffer, with an explicit animal pipeline and reusable mesh/texture resources, per-instance transform and bounded skeletal palette. Render after opaque globe geometry and at the appropriate point in the current pass before UI overlays; test selected-country lift, borders, ocean and depth. Keep SwiftUI labels and hit areas separate. Start with one genuinely skinned visible animal; validate a distinct walk pose versus idle and correct surface occlusion before broad asset import. CPU skinning for a tiny bounded prototype is acceptable if measured; prefer GPU joint palette skinning for sustained multi-animal use. Do not add a generic engine or a third-party runtime dependency.

Use a stable asset cache keyed by species/version; each occurrence owns pose, heading, movement state and presentation only, not copies of GPU meshes. Decode/load asynchronously, prewarm likely animals, cancel stale tasks, manage Metal buffer lifetimes safely, use bounded cache and release inactive resources on mode change, memory pressure and background. Keep existing main-actor controller logic, with an immutable per-frame presentation snapshot passed to the renderer. Avoid publishing full skeleton matrices through SwiftUI per frame. Use renderer's frame timing for visible animation, bounded delta and fixed-step deterministic roaming; reset clocks on resume. No simulation while backgrounded. Preserve existing frame callback and camera gesture ownership.

### 4.2 Sphere placement, scale and movement

Use `GlobeMath.unitVector` and the current renderer's actual coordinate convention. Surface normal = local up; build a tangent frame from heading using a robust reference axis near poles. Root = normal times actual land/sea radius plus appropriate support offset, including country/subdivision lift where applicable. Scale from projected size and existing markerScale to remain legible across zoom and avoid huge geometry at the horizon. At close zoom a model can be slightly larger but must stay within its collision budget. Orient along tangent travel, not camera-facing billboards. Match walk cadence to actual root speed and exported stride, scale consistently, correct foot placement and avoid slide, tilt or clipping. Model-space forward axis and pivot must be calibrated; birds/fish have a distinct appropriate base pose.

Keep the authored occurrence as a stable anchor; roaming offset is separate and ephemeral. A deterministic seed derived from occurrence ID and a bounded fixed-step state machine (idle, move, turn) produces short paths within the approved discovery region. Use sphere-space rotation or geodesic/tangent steps, not naive longitude increments; normalize and wrap date line, handle poles. Land animals must stay on approved land (and within selected permitted country/region where authored), swimmers on water, birds within bounded representative areas with small altitude. Test coast crossing and narrow islands; if no valid path can be found, idle in place. Do not infer a full scientific habitat polygon from country boundaries or game biomes; do not move a marine marker on land just because the original illustrative anchor is on the coast. Review a small model-specific approved anchor or idle/fallback when necessary. No procedural predation or movement that appears to represent real migration.

Keep selection identity stable by occurrence ID. Update the existing projected marker hit point to the rendered position and use the same camera/matrix/viewport, conservative projected footprint, horizon and collision checks. Preserve at least 44pt effective targets and tapping precedence over countries. Freeze/limit the selected animal's roaming if it would evade a tap; tap speaks name once and selects existing occurrence. Reprojection updates every render frame; ranking/density stays on the existing slower clock. At transitions, one visual representation per occurrence; draw the poster until the model is ready, suppress the Canvas illustration only when the model actually draws, restore fallback on eviction/failure and avoid duplicate overlapping images. A model behind Earth, or one outside budget, must not leave a phantom hit target. Fallback markers still participate in the existing collision/selection rules. Avoid per-frame ranking churn and popping; favor stable slots and use existing presence animation (instant when reduced motion).

### 4.3 Detail viewer

For a single selected, eligible animal, replace the artwork area inside `GlobeDetailPanel` with a bounded native RealityKit view using the validated USDZ export (or share Metal model rendering if a measured integration issue warrants it). Drag rotates the animal independently of Earth, with reset/default pose; preserve panel layout, focus, existing speech and facts. Default slow idle, one explicit action to demonstrate locomotion where available; no locomotion if unsupported. In-place clips for detail, no animal walking off card. Respect parent/system Reduce Motion and sound preference, accessible buttons for rotation/action if drag is unavailable. Stop playback on dismissal/background; keep poster on failure or motion-disabled mode. No AR, camera permission, new standalone game scene, or scroll gesture conflict.

## 5. Accessibility and content

Child-first, calm, no startling sounds or forced motion. Honor system Reduce Motion and any existing caregiver override; expose a simple localized parent-level Animated animals setting (default on for eligible devices, off when system preference overrides it). Off = stable original static artwork/poster, no ambient motion or GPU animation work. No essential information conveyed by animation; animal name and existing repeat-speech, accessible ordered list, VoiceOver selection, Dynamic Type, switch/pointer/keyboard and other modes remain functional. Do not remove text, static images or reduce hit target sizes. Test localized name, right-to-left layout and speech using existing Tiko i18n pathways. Animal sound is a separate optional extension and must never overlap spoken names. Preserve fact/region review gates and label representative regions honestly. No telemetry, location access or remote calls. All resources needed by the feature ship locally.

## 6. Proposed performance budgets (measure and adjust, not achieved)

- Initial animation cap: 8 simultaneous globe actors on phone, 12 on tablet; allow fewer if measurement demands. Full-globe distant actors can idle/static; region view prioritizes visible selected/important subjects. Unqualified assets and actors above cap keep their image. No full simulation of 627+ entries.
- Aim <= 5,000 triangles, <= 32 joints and <= 512px textures per initial species (exceptions documented after measurement). One selected detail can use higher LOD if within budget. Prefer shared material/texture, indexed draws and reusable buffers. Use 30 Hz pose updates initially, interpolate visually if needed; render frame rate independent.
- Prototype animal additions <= 10 MB compressed assets; curated expansion target <= 25 MB incremental compressed download, and honor existing total 150 MB compressed target or explicitly record baseline and agree a revised budget. Report actual delta, not raw USDZ size alone.
- Compare baseline vs enabled on oldest supported physical iPhone and iPad and a current device: target 60 fps normal interaction on current, minimum 30 on oldest; collect p50/p95 frame time, peak/steady memory, draw calls, actor/mesh counts and thermal state over 15 minutes of ordinary play and repeated spin/zoom. Aim <= 50 MB added steady memory initially; no monotonic growth across 30 card open/close cycles, no serious thermal state attributable to feature, no launch regression > 0.5s, no network on first launch. If performance fails, lower cap/pose rate, disable animations during gestures if needed, or retain poster mode; never quietly lower device gate. Coordinate TIKO-069 and keep independent baseline.
- Include automated debug-only counters and recording procedure; never collect child telemetry. Simulator checks prove behavior, not hardware performance.

## 7. Implementation order and agent ownership

Each stage has a reviewable outcome. A lead agent owns architecture and final integration; parallelize independent asset audit/export and automated tests after the shared contract is agreed. Use separate worktrees/branches and avoid concurrent edits to GlobeController/Renderer. Follow global Agents guidance: scoped builds using build-slot, generated Xcode projects, real-device tests, separate review and explicit handoff. No paid generation.

1. **Discovery and proof (first action):** inspect latest development and active Globe changes, read the renderer ADR and task board; record baseline and asset/license audit. Implement one independently approved animal with a true skinned walk/idle in the existing Metal pass. Prove occlusion, tangent placement, matching projected selection and fallback. Submit a short screen recording and benchmark before scaling. If source approval or a particular exporter is blocked, prove with a redistributable fixture and explicitly report the blocker.
2. **Reusable export + catalog:** produce manifest and repeatable conversion/validation; approve the small representative slice, generate posters and USDZ preview where allowed. Add resources and tests without changing geography IDs. Independently validate poses and rights.
3. **Living Earth:** implement deterministic bounded movement, land/water/air rules, scale-aware budgets, cache, shared hit targets, reduced motion and robust fallback. Verify zoom, rotation and every other mode. Review recordings across continents and the horizon.
4. **Detail interaction:** integrate single-animal interactive viewer, supported actions, speech and accessibility. Verify gesture precedence, mode switch and memory release. Localize new controls.
5. **Curated expansion and release readiness:** add 20–30 exact species mappings only after asset approval and performance gate; do not promise every species. Expand further in follow-up cards as assets qualify. Update globe.md and iOS README for actual shipped behavior, preserve existing content gates and obtain owner visual approval through review workflow. Submit implementation PR to development, not main; no production deployment or App Store release unless requested. Feature should be independently disableable until hardware and licensing gates are passed.

## 8. Acceptance and verification

- [ ] At least four approved exact-species models in the integrated slice, including a quadruped and a different locomotion class if qualified; actual skinned animation evidence on Earth, not a sprite or whole-model bob.
- [ ] Models obey shared globe camera/depth, correct tangent orientation, zoom scaling, shoreline/pole/date-line handling; no floating or walking through Earth, no motion outside approved bounds, no duplicate image or phantom tap. Land/water/air behavior tested with representative fixtures.
- [ ] Stable hit target follows moving model and selection opens the existing panel, speaks localized name once, preserves camera and repeat speech. All other modes and static-only animals unchanged.
- [ ] Selected animal can rotate and play supported clips in detail, with accessible alternatives, no gesture conflict, poster fallback, memory release.
- [ ] System Reduce Motion and caregiver off state stop movement and skeleton updates, static fallback works, no loss of names or facts; list and VoiceOver remain usable.
- [ ] Missing/corrupt/unsupported assets produce fallback, not crashes or hidden valid animals. Manifest rejects bad references, duplicate IDs, invalid clips, unapproved rights and incompatible mappings; public repository contains only authorized assets. No private source payloads or credentials.
- [ ] Airplane-mode fresh install works for globe, models, detail and supported on-device names; no new account/network requirement.
- [ ] Automated tests: manifest/asset validation; deterministic seeded movement; tangent frame at poles/date line; land/water rejection; projected footprint/selection; density and LOD cap; selection during load, mode switch and background; Reduce Motion and missing asset; existing regression suites.
- [ ] From root: `npm run geography:check`; add the documented model validator to CI and run it. From `apps/globe/ios`: `xcodegen generate`; use build-slot for `xcodebuild -project TikoGlobe.xcodeproj -scheme TikoGlobe -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' test` and supported iPad equivalent. Run focused tests during iteration, full suite once before PR. Attach actual device measurements per section 6.
- [ ] Visual approval: before/after recording on iPhone/iPad at Earth, region and country zoom, land/water/air motion and detail; capture Reduce Motion and fallback; review actual representative species and no misleading geography.
- [ ] Document exact source revisions, asset licenses, validation logs, tests, metrics, bundle delta, coverage count, missing animals, open limitations and rollback switch. No assertion of release readiness without the physical-device and rights gates.

## 9. Explicitly deferred

No globe rewrite, street-level terrain, ecosystem simulation, AR, multiplayer, live tracking, dinosaur mode, new server, Android/web rendering, paid models, full animal library extraction or blanket import of all game assets. The portable manifest should make future renderers possible. No change to release schedule without owner approval.

## 10. Agent kickoff

Claim TIKO-155 on the Tiko board. Start with the one-animal vertical slice, using the existing Metal pass and original marker/selection code. Bring back actual visual proof, asset-provenance status and physical-device baseline before scaling. The plan is intentionally not an implementation claim.
