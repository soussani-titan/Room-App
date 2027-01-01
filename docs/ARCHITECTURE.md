# SpaceDraft: architecture

## 1. The rule everything follows

There is no Mac and no device in the development loop. So: **as much logic as possible lives in pure Swift that compiles and tests on Linux in seconds**, and the Apple-framework layer is kept thin.

| Tier | Modules | May import | Tested by |
|---|---|---|---|
| **Pure** (`Packages/Core`) | SDCore, SDScan, SDSolve, SDParametric, SDDesign, SDPlan2D, SDExport, SDCatalog (index), SDPersistence (format) | Foundation, Observation | Linux, locally and in CI |
| **Platform** (`Packages/Platform`) | SDCapture, SDRender, SDAR, SDPlatformExport, SDDiagnostics, SDUIKit | Apple frameworks | macOS CI: compile, Simulator tests |
| **App** | App | everything | Simulator UI tests, then your phone |

Pure modules must not import `simd`, `CoreGraphics`, `RealityKit` or `UIKit`. The Linux CI job enforces this by failing to compile.

Changes from the brief's module list: `SDConversion` becomes **SDSolve** (pure: square-up, calibration, room adjacency) plus a small RoomPlan adapter in SDCapture. **SDPlatformExport** holds PDF, PNG, video and printing.

## 2. Data flow

```
RoomPlan / ARKit -> SDCapture adapter -> RawScan (immutable, archived)
                                            |
                                   SDSolve: clean, calibrate
                                            v
User edits -> Command -> SDCore.Project (single source of truth)
                              |            |              |
                       SDRender diff   SDPlan2D IR    SDExport
                              |            |              |
                       RealityKit     SVG/DXF/PDF   USDZ/OBJ/CSV/XLSX
```

- **RawScan is never changed.** Adjusted geometry is derived from raw data + measurements + user edits, so any solver improvement can be re-run on old scans.
- **Every edit is an `Edit` value** applied in one place. That gives the crash journal and AR/3D sync. Undo will keep earlier project values, which share storage, instead of hand-written inverses.
- **Rendering is a function of the model.** A pure differ emits entity add/update/remove operations; the RealityKit side only applies them. The differ is tested on Linux.

## 3. Domain model (SDCore)

`Project > Floor > Room, Wall, Opening` and `Project > DesignVariant > Item, Finish, ConstructionPoint`. Variants share the building shell, so "Kitchen A vs B" does not duplicate walls.

- Units: metres, `Double`. Right-handed, Y up, matching ARKit. Centimetres or inches only at the UI edge.
- Room outlines are **computed** from an ordered list of wall sides, never stored, so editing a wall cannot leave a room with a stale shape.
- Walls are centre lines with thickness and two faces. RoomPlan reports surfaces, so thickness comes from paired faces of adjacent rooms, otherwise a flagged default.
- Each face has **raw** position and planned **build-up**; finished = raw + build-up. Both are available to plans and builders.
- Every dimension carries provenance: `scanned`, `calibrated`, `measured` or `manual`. This drives the "(estimated)" flag.
- Stable UUIDs throughout. Snapping and export never depend on array order.

## 4. Calibration (SDSolve)

`Calibrator` has one unknown per side of each room: how far it moves along its normal. Weighted least squares over

- measured lengths and thicknesses (3 mm and 2 mm)
- the scanned length of every other side (12 mm plus 4 mm per metre)
- the scanned thickness of walls seen from both sides (20 mm)
- a very weak pull to the old position, so the home doesn't float away

Wall directions are fixed, which makes every length linear in the unknowns. Overall scale stays 1 unless at least three long measurements agree on another value.

`Floor.unfittedWalls` holds the walls before fitting, so every fit starts from the scan. The result carries a misfit per measurement and names the one that is probably wrong. `Straightener` handles angles separately. See [ACCURACY.md](ACCURACY.md).

`WallLines` (SDCore) is shared by fitting, straightening and dragging: walls in a row form one line, and corners are where moved lines cross, so nothing can come apart.

## 5. Scanning (SDCapture)

`SDScan.ScanFlow` decides everything: `locating > scanning > closing > (scanning | paused | finishing) > finished`. Events go in, actions come out, so heat, tracking loss, interruptions and size limits are tested with scripted events. `ScanController` carries the actions out through a `CaptureDriver`: RoomPlan on the phone, a simulated home in the Simulator.

One `ARSession` is owned by the app and passed to RoomPlan. Each room's raw data is written first, then it is processed while the next room is scanned. Resuming relocalizes to the last `ARWorldMap`. If that fails, the user can finish with the rooms they have or start over; manual alignment comes in M2.

`HomeAssembler` (SDSolve) joins the rooms. It pairs wall faces that look at each other across 5-50 cm, puts one reference line through them, and cuts walls where rooms meet. It assembles both the raw rooms and RoomPlan's own alignment, and keeps the one whose walls fit best.

## 6. Rendering (SDRender)

- `RealityView` for dollhouse, walkthrough and AR. One scene builder, three camera modes.
- Instancing via `MeshInstancesComponent` for repeated items, with one `MeshResource` per catalog item.
- Cutaway: walls whose outward normal faces the camera are hidden, decided by a pure function.
- Few shadow-casting lights; other fixtures contribute without shadows.
- Stills and video through `RealityRenderer`, offscreen.
- Simulator and CI: geometry and entity counts are asserted; pixels are not.

## 7. Plans and exports

`SDPlan2D` produces a **drawing display list**: lines, arcs, text, hatches and layers in real-world units. Backends:

| Backend | Where |
|---|---|
| SVG, DXF R12 | Pure, snapshot-tested as text |
| PDF, PNG, on-screen plan | Core Graphics, same display list |

`SDExport` holds the USDZ, OBJ/MTL, GLB, CSV and XLSX writers, with one shared zip writer. CI on macOS additionally loads each generated USDZ in RealityKit.

On screen, `PlanCanvas` draws the list and turns touches into calls to `PlanEditor` (SDDesign), a value type that owns selection, dragging, snapping and the ruler. It only changes a preview; the floor is saved when the finger lifts.

Export Studio is a pure planner (project + preset -> suggested sections + warnings) with a SwiftUI front end, so "suggest a kitchen section only if a kitchen exists" is unit-tested.

## 8. Persistence (SDPersistence)

`.spacedraft` is a directory package:

```
manifest.json      schema version, app version, ids
project.json       last full save, with a revision number
project.previous.json  the save before it
journal.ndjson     edits since, one per line, each with its revision
versions/          labelled snapshots
scan/<part>/       raw.json, captured.json, room.json, part.json
scan/finished      present once the home was built from all parts
maps/              world maps
assets/ photos/ thumb.jpg
```

Save: append each edit to the journal and sync it; two seconds after editing pauses, write `project.json` atomically, then remove the journal. Load: read the save (or the previous one if it is damaged), then replay only an unbroken run of newer revisions, so a crash at any point neither loses nor repeats an edit. Migrations are pure functions from version N to N+1, each with a frozen fixture.

Backups are a zip of whole packages, restorable into a fresh install under any bundle ID.

## 9. Concurrency

Swift 6 language mode, strict. The project store is `@MainActor`. Solvers, mesh building and exporters are `Sendable` value-in, value-out functions run off the main actor, cancellable, reporting progress by `AsyncStream`. Capture delegates hop into the state machine in one place.

## 10. CI

| Workflow | Jobs |
|---|---|
| `ci.yml` (PR, main) | **core** (Linux: test all pure modules) / **app** (`macos-26`, Xcode 26.6: generate, Simulator tests, unsigned device build, IPA artifact) / **next** (`xcode-27`, compile only, non-blocking) |
| `release.yml` | On `v*` tag **or manual dispatch** with a version (creates the tag itself, in case tags cannot be pushed from the cloud session) |
| `assets.yml` | Linux Blender pipeline, then macOS USDZ load check |

Third-party actions are pinned by commit SHA. Workflows get read-only tokens, except release.

## 11. Privacy

No analytics and no network calls except user-started pack downloads. Logs contain no geometry, names or location. Diagnostics include project data only through an explicit switch that is off by default.
