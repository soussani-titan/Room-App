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
