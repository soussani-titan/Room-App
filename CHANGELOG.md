# Changelog

## 0.2.1

Scan your home.

- Guided scan of the whole home in one go. Walk through a doorway and the next room starts by itself, while the last one is processed in the background. You can also tap Next Room, or turn this off in Settings.
- Live floor plan of the rooms scanned so far, and tips for the moment: position lost, plain walls, heat, a room taking too long.
- Every room is saved as soon as it is finished. After a crash, a call or a restart, continue where you stopped.
- Rooms are joined into one home. Walls between two scanned rooms get their measured thickness; outside walls use 30 cm until you change them.
- Rooms scanned twice count once. Anything doubtful is listed at the end of the scan.
- Add rooms to a finished scan later. Names you gave to rooms are kept.

## 0.2.0

See a home in 3D. Scanning comes next, in 0.2.1.

- Three demo homes: a studio, a two-bedroom apartment of about 60 m2 and a two-floor house.
- 3D dollhouse: one finger circles, two fingers slide, pinch zooms. Walls facing you are cut away, and multi-floor homes have a floor switch.
- Room list with areas. Rooms can be renamed and given a type.
- Every edit is saved the moment you make it. A damaged file falls back to the previous save.
- Library: plan thumbnails, search, sorting, rename, duplicate, and Recently Deleted for 30 days.
- Back up all projects to one file and restore it, even after changing how the app is signed.
- Short introduction on first launch.

## 0.1.0

First installable build.

- Project library: create, list and delete projects. Data is written atomically, and damaged files are kept rather than hidden.
- Settings with a diagnostics file you can share. It leaves out room data unless you turn that on.
- Hidden Device Lab (triple-tap the version in Settings): tests RoomPlan with mesh and depth, merging, finding a room again, occlusion and frame rate.
- CI builds an unsigned IPA. Releases are published automatically when `VERSION` changes on `main`.
