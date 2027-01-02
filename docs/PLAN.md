# SpaceDraft: plan

Status: **approved 2027-01-01**. Verified 2027-01-01. Confidence tags: **[V]** read in a primary source, **[I]** inferred or from general knowledge, **[?]** unknown until tested on the phone.

## 1. Verification results

### CI and toolchain
| Fact | Conf. | Consequence |
|---|---|---|
| `macos-26` (= `macos-latest`) is arm64 with Xcode 26.6 default at `/Applications/Xcode_26.6.app`, iOS 26.5 SDK, and an iPhone 17 Pro Max simulator | V | Primary build image. Pin label and Xcode path; never use `-latest` |
| A separate `xcode-27` image exists (Xcode 27.1 default). Its README lists iOS 27 simulators but no iPhone 17 Pro Max | V | Second, non-blocking compile job |
| Standard runners are free on public repos; larger runners are billed even there. macOS runner: 3-core M1, 7 GB RAM, 14 GB disk | V | Small macOS jobs; everything possible moves to Linux |
| XcodeGen and SwiftLint are not in the image README's tool list | V | Install pinned releases and cache them |
| Swift 6.4.4 runs in the Linux dev container; a package using Codable, `SIMD2`, Observation and Swift Testing built and passed in 8 s. `import simd` fails there | V | Pure-Swift modules get a seconds-long test loop without CI, provided they avoid `simd` and all Apple UI/graphics frameworks |

### Apple frameworks
| Fact | Conf. | Consequence |
|---|---|---|
| iOS 27 is out; the brief assumes "latest iOS 26.x" | V | Deployment target stays 26.0. Must run on both. Need your actual iOS version |
| RoomPlan custom ARSession, `stop(pauseARSession:)`, `StructureBuilder`: iOS 17+ | V | As specified |
| `CapturedRoom`, `CapturedStructure`, **and raw `CapturedRoomData`** are Codable | V | Archive raw data per room, so scans can be reprocessed later |
| Apple's stated limits: rooms to about 9 x 9 m; about 186 m2 total for merged rooms; "works best for single-floor"; at least 50 lux; avoid single scans over 5 min (heat) | V | One uninterrupted whole-home session runs against Apple's own guidance. Needs per-room checkpoints from day one |
| RoomPlan has a `lowTexture` instruction and `deviceTooHot`, `exceedSceneSizeLimit`, `worldTrackingFailure` errors | V | Bare plaster is a known weak case. Each error needs a recovery path |
| `sceneReconstruction` / `sceneDepth` alongside RoomPlan: Apple says a custom world-tracking config is "honored"; forum posts, seen only as search summaries, report depth missing | ? | As-built mesh is unproven. Device test before building on it |
| `RealityView` on iOS exposes occlusion, shadow, collision and physics scene understanding, and accepts our own `ARSession` + configuration | V | Use RealityView everywhere. ARView only if people occlusion fails on device [?] |
| `Entity.write(to:)` writes `.reality`, **not USDZ**. Model I/O documents only OBJ and STL export | V | Own USDZ writer (USDA + 64-byte-aligned stored zip). three.js's USDZ exporter uses this same layout |
| SceneKit is deprecated as of iOS 26 | V | Not used |
| `MeshInstancesComponent` and `PostProcessEffect`: iOS 26. `RealityRenderer`: iOS 18 | V | Instancing and offscreen stills/video are available at our minimum |
| Apple's Object Capture sample does not compile for Simulator | V | Compile it out of simulator builds |
| 120 Hz RealityKit on iPhone | I | Needs `CADisableMinimumFrameDurationOnPhone`; sustained 120 fps furnished is unproven. AR camera is 60 fps |

### Free signing and install
| Fact | Conf. | Consequence |
|---|---|---|
| Free profiles last 7 days; 10 App IDs per 7 days; 3 sideloaded apps | V | One target, no extensions, one App ID |
| App Groups **are** available to free accounts (the brief says no). iCloud, push and Siri are not | V | Still not used. App Intents do not need the Siri capability [I] |
| Increased Memory Limit is not in the free-tier capability table | V | Design for the default limit |
| SideStore's current flow: `iloader` on a computer once, then an on-device VPN (WireGuard, or LocalDevVPN if already present) | V | INSTALL.md follows this |
| LiveContainer declares camera, location and photo-add strings, so the permission prompts can work | V | ARKit/RoomPlan inside it is still untested [?] |
| Inside LiveContainer, extensions do not work [V]. `.spacedraft` file association and App Intents will probably not register [I] | V/I | In-app import/export must cover everything file association would |
| Changing Apple ID, or switching between SideStore, Sideloadly and LiveContainer, probably gives the app a new data container | I | Looks like total data loss. Full backup/restore moves from "later" to M1 |

### Assets
| Source | Result |
|---|---|
| Poly Haven | CC0 [V]. 522 models; 136 match household categories, but many are antique, industrial or not furniture. My estimate is 50-70 usable. API needs an identifying user agent |
| ambientCG | CC0 [V] |
| Kenney Furniture Kit | CC0, 140 models [V]. Flat low-poly; will clash next to PBR models |
| Quaternius | Ultimate Furniture is CC0, 20 models [V]. Other packs may use its own "QAL" licence, so check each |
| KayKit | **Not verified**: page blocks automated reads. Excluded until someone reads the licence |

## 2. Changes to the brief

1. **Calibration is not a global scale.** RoomPlan errors are largely per-wall offsets, not uniform scale [I]. One 3 cm error on a 3 m wall, applied as scale, becomes 15 cm across 15 m. Instead: a weighted least-squares adjustment where measured distances are strong constraints, walls move individually, and a global scale term is enabled only when several long measurements agree.
2. **Finish build-up (new).** You are scanning *unfinished* walls. Plaster, tile and screed shrink rooms by centimetres after the scan, which matters most for kitchens and wardrobes. Each surface gets a planned thickness; plans show raw and finished dimensions.
3. **Checkpointing moves from M2 to M1.** After each room: save raw data, `CapturedRoom` and world map. A crash or overheating costs one room, not the home.
4. **Backup/restore moves to M1**, for the data-container reason above.
5. **Device lab in M0.** v0.1.0 includes a hidden screen that runs the unproven tests (§4) and exports results. It also yields the first real RoomPlan JSON, whose format Apple does not document.
6. **Catalog is parametric-first.** Free CC0 sources cannot supply 300 good, modern, stylistically consistent items. Target: roughly 200+ parametric entries and 60-90 curated models. Presets of one generator count as entries, and the README will say so. Kenney models are fallback only.
7. **Own small writers** for USDZ, OBJ, DXF, SVG, CSV, XLSX and GLB. One zip writer serves several. No dependency, and all testable on Linux.
8. **No `UIRequiredDeviceCapabilities` beyond `arkit`**, so the demo flow still runs in Simulator.

## 3. Milestones

Each ends with green CI, an unsigned IPA, a tagged release, a changelog entry and a device checklist. Scope follows §10 of the brief except where noted.

| Release | Scope | Exit test |
|---|---|---|
| **v0.1.0 M0** | XcodeGen project, packages, CI, release flow, diagnostics, INSTALL, empty library, **device lab** | IPA installs and launches on your phone |
| **v0.2.0 M1a** | Domain model + migrations, 3 demo homes, dollhouse, library, autosave + journal, **backup/restore**, onboarding | Demo home opens in a Simulator UI test |
| **v0.2.1 M1b** | Guided scan, coaching, **per-room checkpoints + resume**, merge, conversion | You scan at least 2 rooms and they line up |
| **v0.3.0 M2a** | 2D plan, measure, wall/opening editor, calibration solver, **finish build-up**, units | Solver tests; your tape check |
| **v0.3.1 M2b** | Quality score, room rescan **that keeps edits**, multi-floor, manual rooms/balconies, wall views, walkthrough, versions, document type | Device checklist |
| **v0.4.0 M3a** | Placement, snapping, undo, parametric catalog (271 items) | Furnish a demo home in a UI test |
| **v0.4.1 M3b** | AR placement, relocalization, manual alignment, measuring in 3D and AR, as-built mesh moves to M4, after the lab test | AR drift readout on device |
| **v0.4.2 M3c** | Export Studio v1 and all its writers | Exporter tests; USDZ opens in Quick Look |
| **v0.5.0 M4a** | Kitchen planner: layouts, corners, islands, single cabinets, front views and cabinet list | Cabinet sums equal the wall run exactly |
| **v0.5.1 M4b** | Furniture to measure: wardrobes, closets, shelves, TV walls, desks; joiner's drawings | Sums exact here too |
| **v0.5.2 M4c** | Paint, wallpaper, tiles, floors and ceilings in real sizes, with amounts to buy | A tile measures the same in AR as in real life |
| **v0.5.3 M4d** | Space check: collisions, blocked doors, narrow ways, space in front of things; in the plan, in 3D and as a report | The demo homes show only places that really are narrow |
| **v0.5.4 M4e** | Design variants: copy, compare, switch in AR and in the walkthrough | A corrected wall carries the furniture of every design along |
| **v0.5.5 M4f** | Styles of doors, windows and passages; curtains and blinds in the window's size | A sliding door needs no space to swing, but free wall beside it |
| **v0.5.6 M4g** | Fit check in the real room with LiDAR, without a scan | Off by less than 3 cm against a tape, on device |
| **v0.5.7** | Scans that are always kept, furniture and open areas from scans, camera picture in AR | On device: every scanned room is there afterwards |
| **v0.5.8 M4h** | Light by day, time and north; lamps that shine; lowered ceilings; bathroom planner; stairs with the opening in the floor above | Sun within 1° of the almanac; each room's daylight within the range of the handbook formula; one can walk up and down every kind of stairs in a test |
| **v0.6.0 M5a** | Sockets, switches, lights, pipes and heating: suggested, placed, checked, numbered plan and list; shopping list with prices | Nothing suggested on a window, behind a wardrobe or by the tub in any demo home |
| **v0.6.1 M5b** | Furnish for Me: six styles, 13 sets of colors, one room or all | Every demo home is furnished without a single problem in the space check |
| **v0.6.2 M5c** | Photos with real light from the walkthrough and for every room in an export | Light adds up within 4 % in a closed room; grain is gone at 24 rays a pixel |
| **v0.6.3 M5d** | Video tour of the rooms | The camera stays inside every room of the demo homes; on device: no flicker |
| **v0.6.4 M5e** | Paint and floors on the real walls in AR, before and after | On device: real furniture stays in front of the paint, and the line has no jump |
| **v0.6.5 M5f** | 389 catalog items, App Intents | On device: whether shortcuts appear in LiveContainer |
| **v0.6.6 M5g** | The home as one offline web page | CI opens the page in Chrome. On device: what an iPhone shows of it |
| **v0.7.0 M6a** | Speed: less work per picture, measurements in the log and on screen | On device: 60 pictures a second in the demo house, in the walkthrough and in AR |
| **v0.7.1 M7a** | Photos of walls in their place, a reminder to back up | On device: how far a pipe in a photo is from the real one |
| **v0.8.0 M7b** | Own 3D models | A maker's USDZ and a free GLB with the right size in AR |
| **v0.8.1 M7c** | Scan your own furniture, colors of imported models | A chair of yours with the right size and colors |
| **v0.8.2 M7d** | North from the scan, less motion for those who ask for it | The arrow on the plan against the compass app |
| **v0.6.x M5** | AR paint, asset pipeline and packs; catalog >= 300 | Full design book from a demo home |
| **v0.7-1.0 M6-M8** | Performance, polish, v1.0 | §13 of the brief |

## 4. Device lab: questions only the phone can answer

1. Does mesh reconstruction keep producing anchors while RoomPlan runs, if the configuration is set before, or re-applied after, the session starts?
2. Is scene depth available at the same time?
3. Does a saved world map relocalize in a bare-walled room, next day, and after changes?
4. Do people occlusion and mesh occlusion both work in RealityView?
5. What frame rate does a dense synthetic scene hold?
6. Does all of this also work inside LiveContainer?

## 5. Top risks

| Risk | Likelihood / impact | Response |
|---|---|---|
| Tracking is poor on bare plaster | High / High | Coaching, checkpoints, tape or posters as temporary texture, manual drawing as a full alternative to scanning |
| World map fails after plastering or painting | High / Med | 2-3 point alignment is a normal path, not an error path |
| No device in the loop; only you can confirm AR | Certain / High | Lab first, diagnostics bundle, thin AR layer over tested pure code |
| Users trust dimensions too much | Med / High | Estimated flags, residuals, "verify on site" on every export |
| Public repo exposes your home's floor plan | Med / High | Diagnostics default to **no** project data; real scans are never committed; `.gitignore` blocks `.spacedraft` files |
| Scope outruns quality | High / High | Split releases; defer in DECISIONS.md rather than ship half-working features |
| Simulator cannot validate GPU visuals or speed | High / Med | Test scene graphs and geometry numerically; performance is confirmed only by your checklist |

Accuracy: I found no rigorous per-wall error figure for RoomPlan. Anecdotes run from about 1-3 cm to 15 cm. The app will report residuals from *your* measurements instead of quoting a number.

## 6. Owner decisions (2027-01-01)

| Topic | Decision | Effect |
|---|---|---|
| Calibration, finish build-up | Approved | As §2.1 and §2.2 |
| Home size | About 50-60 m2, with headroom wanted | Test and tune at 60 m2; support up to Apple's 186 m2 |
| Scanning | Split automatically into parts and process each one | Auto-segmentation: cut at doorways, or on a time/heat limit, and process each part while the next is scanned. Cuts inside a room are a last resort because they leave a seam |
| Install | **LiveContainer** | It becomes a primary, tested target. The first device-lab run must happen inside it |
| Phone OS | "Latest" | Assume iOS 27.x. Exact build comes from the lab report |
| Catalog | Existing free catalogs plus well-known brands | See below |
| USDZ | Own exporter | As §2.7 |

**Brands.** This relaxes the brief's "no brand names" rule. Manufacturers' 3D models and logos are generally not licensed for redistribution, and this repo is public. So branded entries use the real product name and published W x D x H, with a source link and date, on our own generic geometry. No logos, no copied models. If a brand offers a USDZ for download, you can import it privately on the phone.

## 7. Not verified

- "SpaceDraft" trademark or App Store name conflicts.
- Licences of individual catalog items. Each is checked as it is added.
- SwiftLint, XcodeGen and GLB-loader versions and licences; pinned and recorded in M0 and M3.

## 8. Sources

Runner images: github.com/actions/runner-images (README, macos-26-arm64, xcode-27-arm64). Runners and billing: docs.github.com/en/actions/reference/runners/github-hosted-runners, docs.github.com/en/billing/concepts/product-billing/github-actions. Apple: developer.apple.com/documentation (roomplan, realitykit, arkit, modelio, scenekit), WWDC22 10127, WWDC23 10192, developer.apple.com/help/account/reference/supported-capabilities-ios, developer.apple.com/support/compare-memberships. Install: docs.sidestore.io, livecontainer.github.io/docs, sideloadly.io. Assets: polyhaven.com/license, docs.ambientcg.com/license, kenney.nl/assets/furniture-kit, quaternius.com.
