# Decisions

Short ADRs. Evidence is in PLAN.md §1.

| # | Decision | Why | Status |
|---|---|---|---|
| 1 | Build with Xcode 26.6 on `macos-26`; deployment target 26.0; `xcode-27` is compile-only | Meets the 26.0 minimum with a matching Simulator, and gives early warning on 27 | Accepted |
| 2 | Logic in Linux-compilable pure Swift | No Mac; a seconds-long loop instead of a CI round trip | Accepted |
| 3 | RealityView everywhere; ARView only if a device test forces it | Scene understanding and custom ARSession are supported | Accepted; people occlusion open |
| 4 | No SceneKit | Deprecated as of iOS 26 | Accepted |
| 5 | Own USDZ writer | RealityKit writes `.reality`; Model I/O documents only OBJ/STL | Accepted |
| 6 | Constrained calibration, not global scale | Scaling from one short wall magnifies its error | Accepted |
| 7 | Model finish build-up (raw vs finished) | The home is unfinished at scan time | Accepted |
| 8 | Checkpoints and backup in M1 | Apple's heat and size guidance; data containers tied to signing identity | Accepted |
| 9 | LiveContainer and direct SideStore are both supported installs | The owner uses LiveContainer. No feature may depend on extensions, file association or App Intents | Accepted |
| 10 | Parametric-first catalog; KayKit excluded until its licence is read | CC0 supply is too thin and too mixed in style | Accepted |
| 11 | Scans are segmented automatically, preferring doorways | Owner request; also fits Apple's 5-minute guidance | Accepted |
| 12 | Branded catalog entries: real names and published dimensions on our own generic geometry; no logos or manufacturer models | Owner wants brands; the repo is public and those assets are not ours to redistribute | Accepted; overrides the brief's "no brand names" |
| 13 | Two Swift packages, `Core` (pure, Linux) and `Platform` (Apple), with one target per module | One manifest per tier enforces the boundary; 13 manifests would not add anything | Accepted |
| 14 | Our own code joins the rooms; RoomPlan's `StructureBuilder` only offers a second alignment, and the version whose walls fit best wins | Apple doesn't document how it aligns rooms, and it can fail. Facing surfaces also give real wall thickness, which RoomPlan doesn't report | Accepted; compare both on device |
| 15 | Walls carry a `shift` from their reference line | Keeps each room's measured size while neighbours share corners. Averaging would spread drift between rooms into every room | Accepted |
| 16 | After an interruption, always relocalize before scanning on | AR coordinates can move while the app is away, without any error. New rooms would then be misplaced | Accepted |
| 17 | Use RoomPlan's own view and coaching; our tips only add what it doesn't cover | Less to get wrong without a device, and no contradicting messages | Accepted |
| 18 | Tape measures move each side of a room on its own, in one linear least-squares fit. Scanned sizes, not positions, hold the rest in place | With sizes as the reference, a corrected room pushes its neighbours aside instead of squeezing them. Directions stay fixed, so lengths are linear in the unknowns and one pass is exact | Accepted |
| 19 | A wall edit stores the whole changed floor, not the operation | Replaying the journal after an update can't give a different result when the editing code has changed. A floor is a few tens of kilobytes | Accepted |
| 20 | Moving a wall by hand drops the tape measures it contradicts | The newest decision wins. Keeping both would make the wall spring back at the next measurement. The app says so, and undo restores them | Accepted |
| 21 | Plans are a display list in metres, with text and line widths in points | One drawing serves the screen and SVG now, PDF and DXF later, and can be tested as text | Accepted |
| 22 | Adding rooms to a finished scan rebuilds the home and loses wall edits, after a warning | Merging edits into a new scan needs the room-by-room replacement planned for M2b | Replaced by 24 |
| 23 | Measuring in 3D and AR moves from M2 to M3b | It needs the AR session and hit testing that M3b builds. The plan's ruler and the ceiling height cover M2 | Accepted |
| 24 | New and rescanned rooms are put into the existing home one by one. Only a home nobody has edited is rebuilt from all scans | Replaces 22. Edits survive; a rebuild still aligns better when there is nothing to lose. New rooms move reference lines, never the surfaces of existing rooms | Accepted |
| 25 | Scan quality comes from three shares: time without good tracking, wall length RoomPlan isn't sure of, and outline without walls. Limits for fair / poor: 10 / 30 %, 15 / 50 %, 10 / 30 % | RoomPlan has no quality figure of its own. The limits are guesses | Adjust after device feedback |
| 26 | A project travels as one zip named `.spacedraft`, the same format as a backup; inside the app it stays a folder | iOS handles single files far better than packages in AirDrop, mail and chat. One format to read, and restoring never overwrites | Accepted; deviates from the brief's package |
| 27 | Opening files also works from inside the app | Inside LiveContainer iOS never learns the app's file type, so Open In can't be relied on | Accepted |
| 28 | Floors are lined up by dragging one over the other with snapping, or by turning it. Stitching separately scanned parts by 2-3 points waits for M3b | Scans of one session share coordinates already. Point alignment needs the same tools as AR relocalization | Accepted |
| 29 | Walking is a pure 2D collision check against wall outlines, not a physics engine | Exact, testable on Linux, and doors need no special case. No stairs yet: floors are switched by a button | Accepted |
| 30 | All 271 catalog items are built in code; the pipeline for downloaded models moves to the packs of M5 | Exact sizes, free resizing and recolouring, one style, no licences, and under 1 MB in all. Downloaded models can add realism later, where code can't reach it | Accepted; deviates from the brief's M3 pipeline |
| 31 | Catalog pictures are drawn on the phone by our own small renderer, not shipped | Always match the shapes, cost no download size, and can be looked at on Linux before a release | Accepted |
| 32 | Furniture stands against finished surfaces, and 3D shows the finished home | A wardrobe that fits only before the plaster is on doesn't fit | Accepted |
| 33 | An item keeps its position, not a link to its wall. When walls move, whatever stood within 3 cm of one is put back against it | No broken links after rescans, splits and joins, and undo needs nothing special | Accepted |
| 34 | A home with furniture is never rebuilt from all scans | The walls would move under the furniture. Extends 24 | Accepted |
| 35 | Undo stores the whole content but writes the smallest edit that reaches it | Undo can't drift from what was there, and the journal stays small | Accepted |
| 36 | AR uses `ARView`; the other 3D views keep RealityView | ARView is not deprecated, lets us own the session (world maps, planes, mesh), and has people and mesh occlusion and grounding shadows built in. Apple's forum has open reports of RealityView losing the camera picture after an earlier 3D view | Accepted; replaces 3 for AR |
| 37 | The design is placed by recognizing walls. A saved world map only speeds it up, and is given up on after 12 seconds | Plaster, paint and furniture change what a map remembers, but not where the walls are. The plan is the better map | Accepted |
| 38 | The app places the design by itself only when a single position fits the walls it has seen. Otherwise it asks, or takes corners by hand | Rooms repeat and are symmetric. A design turned by 180° looks plausible and is useless | Accepted |
| 39 | Walls of the plan hide what is in other rooms, even where the phone has not seen the wall yet | Without this you see the whole home's furniture through the walls until LiDAR has covered them | Accepted |
| 40 | The world map for AR is saved when leaving AR, apart from the scan's maps | It knows the room as it looks now, and a bad one can't harm the scan | Accepted |
| 41 | Pages are laid out in `Core` as drawings in points; UIKit only paints them | The whole document can be tested and looked at on Linux. PDF, PNG and preview can't differ | Accepted |
| 42 | Plans use the usual scales (1:20 to 1:1000). One that doesn't fit at the chosen scale gets the next that does, with a warning | A plan you can't put a ruler on is a picture. Splitting one over several sheets is not worth it for homes | Accepted |
| 43 | USDZ holds a text layer (`.usda`), not a binary one | The format allows both, the checker accepts it, and the writer stays small and testable. Files are larger: about 5 MB for a furnished apartment | Accepted; check Quick Look on the phone |
| 44 | Own XLSX writer, about 150 lines on top of our zip writer | The brief allows XLSX only with a small free writer. Numbers stay numbers, which CSV can't promise in every language | Accepted |
| 45 | Presets show only what exists: no kitchen maker, electrician or video yet | An empty promise in the first screen is worse than a short list. They come with their contents in M4 and M5 | Accepted; the brief lists them for M3 |
| 46 | No HTML viewer yet | USDZ opens without an app on Apple devices. A bundled viewer adds about 1 MB and a second renderer to keep working | Revisit in M5 |
| 47 | A kitchen is stored as a plan next to its pieces, and the pieces are ordinary furniture | Everything that handles furniture works at once. If pieces are moved or recoloured by hand, the plan stays as it was and the next update overwrites them | Accepted |
| 48 | Own search for the layout, in 5 cm steps with costs, not fixed templates | Real walls have doors, windows and odd lengths. Costs for working order and standard widths cover them all, and each rule is one number to tune | Accepted; costs are guesses until someone plans a real kitchen with it |
| 49 | Planning again drops changes to single cabinets, with undo in the planner | Keeping them would need to guess which cabinet of the new row is the old one. The screen says so beforehand | Accepted |
| 50 | The planner shows a picture from our own renderer, not a second 3D view | Two RealityViews at once are a known source of blank ones, and a picture is enough to choose a colour. An optimized build draws it in under half a second on a server; the phone is still to be timed | Accepted |
| 51 | Journal entries keep full kitchens and their pieces | Same reason as 19 | Accepted |
| 52 | Furniture built to measure is an ordinary item with its own joinery, edited in metres that always add up | One editor serves built-ins and every cabinet of the catalog. Nothing new to store, move, export or undo | Accepted |
| 53 | 1 cm stays free beside solid walls and under the ceiling | Walls are never quite straight, and a scan is off by more than that. A joiner closes the gap with a strip | Accepted; the sizes still have to be measured on site |
| 54 | Tiles, wood and wallpaper are computed, not photos from CC0 libraries | Any size, joint, layout and colour is possible, the app stays small, and there are no licences to track. They look cleaner than real material, more like a drawing than a photo | Accepted for now; deviates from the brief. Photo textures can come as packs in M5 |
| 55 | Own deflate for the pictures in exports | Core has no zlib on every platform, and uncompressed pictures made a USDZ several times larger. Decoding with other tools gives the same pixels | Accepted |
| 56 | Coverings are stored per room edge and follow when the outline changes | Two rooms share a wall but not its paint | Accepted |
| 57 | The limits for space are a table in Swift with a source for each number, not a data file | Checked by the compiler, no file to load or break, and as easy to change. Numbers without a published source say "Rule of thumb" | Accepted; deviates from the brief's data file |
| 58 | Ways are measured on a grid of 4 cm, along the widest path to each thing | Handles any shape of furniture and room with one method. Results are rounded to what a scan can promise anyway | Accepted |
| 59 | The app places furniture with the same check, and prefers a spot without trouble | Otherwise it would complain about its own work. Costs up to 24 tries, which is quick only in an optimized build | Accepted |
| 60 | Designs differ in furniture, kitchens and coverings, never in walls | One home, one set of measurements. Plans with moved walls need a second project for now | Accepted |
| 61 | Showing another design is no undo step. Undo goes back to the design it changes | You switch often while comparing. Undoing your way through that would be tedious, and a change you can't see would be worse | Accepted |
| 62 | Designs are compared as two plans, not two 3D views. In 3D you switch in place | Same reason as 50, and a change in place is easier to see than two small pictures | Accepted |
| 63 | The style of a door or window belongs to the home, not to a design | Like walls, they are there before the furniture. Trying two kinds of doors needs a copy of the project | Accepted |
| 64 | An opening stores a style only when it differs from the usual one | Old projects need no migration, and the usual number of window parts follows the width | Accepted |
| 65 | The fit check is a screen of its own, and looks only at what LiDAR sees | It has to work in a shop, in a friend's home or before the first scan. Planned furniture is what the Space Check is for | Accepted |
| 66 | Surfaces may reach 3 cm into the box before it counts as blocked. Less than 6 cm to spare in total is shown as "just fits" | LiDAR meshes are off by about that much. Without it, a wall behind a sofa would be a collision | A guess until the device test has numbers |
| 67 | The place for the sun comes from the phone's time zone, not from its location | No permission, works offline. The sun is usually off by less than 10°, which moves a patch of sun but rarely changes which windows get it. In the widest zones, such as China's, it can be 30° | Accepted; the project can store an exact place later |
| 68 | Every room gets its own surrounding light, computed from windows, doors and lamps. Light that has bounced is spread evenly | RealityKit lights everything alike and has no bounced light. This shows which rooms are dark, which is what matters for a design, at no cost per frame. Real light is uneven within a room | Accepted; a path tracer for still pictures is planned for M5 |
| 69 | The sun in the walkthrough is capped at about three times the brightness of a white wall | It is a hundred times brighter in reality, and the floor would be a white hole | Accepted |
| 70 | Only lamps in the room one stands in, and in rooms open to it, shine as real lights, at most eight | Lights of RealityKit without shadows go through walls. Other rooms get the same amount of light as surrounding light | Accepted |
| 71 | The sky is computed, not a CC0 HDRI from a library | A photo shows one place at one time. The app stays small, and there is no licence to track | Accepted; deviates from the brief |
| 72 | The 3D view from above keeps its studio light | Its ceilings and nearest walls are cut away, so sun would fall where it never does | Accepted |
