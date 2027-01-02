# SpaceDraft: architecture

## 1. The rule everything follows

There is no Mac and no device in the development loop. So: **as much logic as possible lives in pure Swift that compiles and tests on Linux in seconds**, and the Apple-framework layer is kept thin.

| Tier | Modules | May import | Tested by |
|---|---|---|---|
| **Pure** (`Packages/Core`) | SDCore, SDScan, SDSolve, SDParametric, SDPhoto, SDDesign, SDPlan2D, SDExport, SDCatalog (index), SDPersistence (format) | Foundation, Observation | Linux, locally and in CI |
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
- **Every edit is an `Edit` value** applied in one place. That gives the crash journal and AR/3D sync. Undo keeps earlier project values, which share storage, and writes the smallest edit that leads back to one.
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

One `ARSession` is owned by the app and passed to RoomPlan. Each room's raw data is written first, then it is processed while the next room is scanned. Resuming relocalizes to the last `ARWorldMap`. If that fails, the user can finish with the rooms they have or start over; manual alignment comes in M3b.

`HomeAssembler` (SDSolve) joins the rooms. It pairs wall faces that look at each other across 5-50 cm, puts one reference line through them, and cuts walls where rooms meet. It assembles both the raw rooms and RoomPlan's own alignment, and keeps the one whose walls fit best.

`HomeUpdater` decides what a later scan does: an untouched home is assembled again from all scans, an edited one gets each new room through `RoomInserter`, which joins it to the walls around it. Rooms drawn by hand take the same path.

## 6. Rendering (SDRender)

- `RealityView` for dollhouse, walkthrough and AR. One scene builder, three camera modes.
- Instancing via `MeshInstancesComponent` for repeated items, with one `MeshResource` per catalog item.
- Cutaway: walls whose outward normal faces the camera are hidden, decided by a pure function.
- Few shadow-casting lights; other fixtures contribute without shadows.
- Stills and video through `RealityRenderer`, offscreen.
- Simulator and CI: geometry and entity counts are asserted; pixels are not.

### Light

- `SDCore/Site.swift`: where north is on the plan (stored in `Building.site`), the sun's position for a date and place, and a place for each time zone (`TimeZonePlaces`, made by `scripts/timezones.py`).
- `SDParametric/Light`: `Sky` gives lux for a clear sky. `HomeLight` spreads daylight and lamp light over the rooms: each room is a box whose light leaves through its surfaces and doors. `LightScene` scales the result to what eyes that are used to the room see.
- `SDRender/LightRig.swift` shows a `LightScene`: one image-based light per room, the sun with a shadow map fitted to the home, and up to eight lamps. `HomeScene.parts(isLitByRoom:)` splits walls by side, because each side belongs to another room.

### Photos (SDPhoto)

- `PhotoScene` turns the home into triangles with colors, windows and lamps, and sorts them into a tree so that a ray finds what it hits quickly. Windows and the patches of sun that they let in are treated as lamps.
- `Tracer` follows light backwards from the eye, in lux. `Photo` does that for every pixel, several times, on all cores. The dice are the same every time, so the same photo always comes out.
- `Cleaner` removes the grain. It evens out only the light, not the colors, and only within a surface. `Negative` decides how bright and how warm the picture is, which can be changed afterwards.
- The best place for a photo of a room comes from `Walker`, which also decides where a walkthrough starts.

## 7. Plans and exports

`SDPlan2D` produces a **drawing display list**: lines, arcs, text, hatches and layers in real-world units. Backends:

| Backend | Where |
|---|---|
| SVG, DXF R12 | Pure, snapshot-tested as text |
| PDF, PNG, on-screen plan | Core Graphics, same display list |

`SDExport` holds everything that leaves the app:

- `ExportModel` turns a project into named parts with plain materials. `USDWriter`, `OBJWriter` and `GLBWriter` write it. The 3D view uses the same material table.
- `Schedules` makes `Table`s of rooms, openings and furniture, for PDF, CSV and XLSX alike.
- `ExportPlan` is what the user chose: parts in order, paper, scale, rooms. It knows which parts a home has something for, and what to warn about.
- `DocumentLayout` turns a project and a plan into pages. A page is a drawing in points. `PagePainter` (SDPlatformExport) paints it into a PDF or a picture.
- One zip writer serves USDZ, OBJ, XLSX and backups.

Set `EXPORT_SAMPLES` to a folder when running the Core tests to keep the files and look at them.

On screen, `PlanCanvas` draws the list and turns touches into calls to `PlanEditor` (SDDesign), a value type that owns selection, dragging, snapping and the ruler. It only changes a preview; the floor is saved when the finger lifts.

## 8. Furniture (SDCatalog, SDDesign)

`PlacedItem` (SDCore) is a position, an angle, a size and colors, plus the id of its catalog item. The catalog (SDCatalog) says what it is, which sizes it allows and where it goes: floor, wall, ceiling, on top of something, or in a window. `FurnitureMesher` (SDParametric) builds the shape, for the 3D view and for the catalog pictures.

- `Surroundings` describes what an item can touch: finished wall faces with their openings, other items, window centres.
- `ItemSnapper` turns a wanted position into the one it snaps to, with the guides to draw.
- `ItemSpots` finds a place for a new item, `ItemPartners` knows what belongs together.
- `ItemEditor` is the furniture counterpart of `PlanEditor`, and the plan and the 3D view share it. Items change in a preview and are saved when the finger lifts.
- `ItemFollower` puts furniture back against its wall after the walls changed.

### Kitchens

`Kitchen` (SDCore) is a plan: rows along walls or free in the room, each a list of units with a width, plus wishes and style. Its pieces are ordinary `PlacedItem`s in one group whose ID is the kitchen's. They carry their own cabinet or worktop in `joinery`, so AR, plans and exports need to know nothing about kitchens.

- `KitchenSite` finds lines along the walls and what is free on them: no doors, door swings, low windows or pillars.
- `KitchenFiller` fills those lines in steps of 5 cm with a beam search. It works in whole millimetres, and a filler panel takes the rest. The same input always gives the same plan; a seed gives the alternatives.
- `KitchenPlanner` tries walls and ways to go around corners, and keeps the cheapest plan. `WallUnits` hangs the wall cabinets, and `KitchenEditor` changes single units.
- `KitchenBuilder` turns the plan into pieces with IDs that stay the same when it is changed.
- `KitchenDraft` is the planner screen's state with its own undo. The app changes it in the background.
- `KitchenElevation` (SDPlan2D) draws the front view for the screen and the exports.

### Furniture built to measure

A piece is a `PlacedItem` whose `joinery` is a `Cabinet`: columns and rows with a fill, and doors in front of them.

- `BuiltIn` (SDCatalog) has the kinds and how each starts out.
- `CabinetEditor` changes columns and rows. Widths always add up to the piece, heights to what is inside it.
- `BuiltInDraft` finds free stretches of wall, moves and fits the piece there, and has its own undo. It opens any cabinet of the catalog that stands on the floor.
- `CabinetElevation` (SDPlan2D) draws the front view for the screen and the exports.

### Walls, floors and ceilings

`RoomSurfaces` (SDCore) says what covers each surface of a room. It belongs to the design, not to the building, so walls can move without losing their paint. A `Covering` is a kind with colours and real sizes.

- `Coverings` (SDCatalog) has the ones to start from, and the share of offcuts for each kind.
- `CoveringTexture` (SDParametric) computes the picture of one repeat, together with its size in metres. There are no image files. The 3D view, the swatches and the exports use the same pictures.
- `WallMesher` cuts a wall's face into zones, one per room and covering. Texture coordinates are metres along the wall, so tiles are never stretched and run on across walls in one line.
- `SurfacesDraft` (SDDesign) is the screen's state with its own undo.
- `Project.surfacesFollowing` moves coverings to the new edges when a room's outline changes.
- `Schedules.finishes` adds up areas without openings.

### Doors and windows

- `Opening.Style` (SDCore) says what a door, window or passage looks like. It is optional: `shownStyle` falls back to the usual one, which depends on the kind and the width. `Floor.swing(of:in:)` is the single place that decides which way a door opens or slides.
- `OpeningMesher` (SDParametric) builds them in 3D, `OpeningSymbol` (SDPlan2D) draws them from above and from the front. Leaves are parts of their own, so the walkthrough can hide them.
- `DoorCheck` turns hinged leaves, both halves of double ones, and slides sliding ones along their wall. `KitchenSite` keeps the same wall free.
- `ItemSpots.dressing(_:for:)` gives a curtain or blind the size of its window.

### Designs

A `Project` has one `Building` and several `Design`s; one of them is shown. `Project.items`, `kitchens` and `surfaces` are those of the design being shown.

- A copy keeps the identity of its pieces, so `DesignComparison` can tell moved from replaced.
- Changes to walls and rooms go through all designs (`furnitureFollowing`, `surfacesFollowing`, `deletingItems`).
- `Edit.showDesign` is saved like any edit, but isn't put on the undo stack.

### Space check

`DesignChecker` (SDDesign) looks at one room at a time and returns `Finding`s: what, where, how much space there is and how much is wanted. A finding never blocks anything.

- `Solid` is the shape an item takes up at floor level, in the air or flat on the ground. Chairs and rugs are soft: they can be pushed aside or walked on.
- `Surveyor` measures free space with rays from an item's front, side or back.
- `WalkwayCheck` finds the widest way from the doors to each thing on a 4 cm grid, and the narrowest place on it.
- `Guidance` has every limit with its source.
- `ItemSpots` asks the same checker, so what the app places by itself is free of trouble.
- `SDExport` depends on `SDDesign` for the report.

Set `CHECKS` to a folder when running the tests to see the demo homes with their marks.

## 9. AR (SDSolve, SDAR)

`HomePlacement` maps the plan into the AR world: a position, a turn and the height of the ground. Everything AR shows hangs on it.

- `HomeAligner` (SDSolve) finds placements from the walls ARKit has detected. It keeps only those where no seen wall contradicts the plan, and treats wall pieces in one line as one wall, so a long wall isn't counted as two proofs.
- `PlacementGuide` (SDSolve) is the state machine: looking, asking, pointing at corners, placed. Once placed, it follows drift in small steps and notices when a saved map put the home in the wrong place. Both are pure and tested with made-up walks through the demo homes.
- `ARDriver` (SDAR) is the thin part that needs a phone: session, planes, rays, world map. `SimulatedARDriver` plays a bare home somewhere else and turned, so UI tests can go through the whole flow.
- `DesignOverlay` shows the design in one of three looks. Invisible walls from the plan hide what is in other rooms.

### Does it fit?

`FitController` (SDAR) aims a `FitBox` at the real floor, and `FitBox.snapped(to:)` (SDSolve) puts it against the walls ARKit has found. About twice a second, `FitCheck` turns the LiDAR triangles around it into points 3 cm apart, off the main actor, and counts what is inside the box and how far the next surface is on each side. Places without seen floor are never called free. Nothing here needs a project.

## 10. Persistence (SDPersistence)

`.spacedraft` is a directory package:

```
project.json       last full save, with its schema version and a revision number
project.previous.json  the save before it
journal.ndjson     edits since, one per line, each with its revision
versions/<id>/     project.json, version.json
scan/<part>/       raw.json, captured.json, room.json, part.json
scan/finished      present once the home was built from all parts
scan/home.json     which parts it was built from, and how it looked then
maps/              world maps of the scan, and design.worldmap with design.json for AR
assets/ photos/ thumb.jpg
```

Save: append each edit to the journal and sync it; two seconds after editing pauses, write `project.json` atomically, then remove the journal. Load: read the save (or the previous one if it is damaged), then replay only an unbroken run of newer revisions, so a crash at any point neither loses nor repeats an edit. Migrations are pure functions from version N to N+1, each with a frozen fixture.

Backups are a zip of whole packages, and a shared project is the same with one package. Both are restorable into a fresh install under any bundle ID.

## 11. Concurrency

Swift 6 language mode, strict. The project store is `@MainActor`. Solvers, mesh building and exporters are `Sendable` value-in, value-out functions run off the main actor, cancellable, reporting progress by `AsyncStream`. Capture delegates hop into the state machine in one place.

## 12. CI

| Workflow | Jobs |
|---|---|
| `ci.yml` (PR, main) | **core** (Linux: test all pure modules) / **mac** (`macos-26`, Xcode 26.6: unsigned device build, IPA artifact, then Simulator tests with screenshots; one job, because GitHub lends this account one or two Macs at a time) / **xcode27** (compile only, non-blocking, pull requests only) |
| `retry.yml` | Runs a job on `main` again when GitHub never gave it a Mac |
| `release.yml` | On `main`: runs `ci.yml`, then publishes the IPA and creates the tag when `VERSION` is new |
| `assets.yml` | Linux Blender pipeline, then macOS USDZ load check |

Third-party actions are pinned by commit SHA. Workflows get read-only tokens, except release.

## 13. Privacy

No analytics and no network calls except user-started pack downloads. Logs contain no geometry, names or location. Diagnostics include project data only through an explicit switch that is off by default.
