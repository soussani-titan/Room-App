# Changelog

## 0.1.0

First installable build.

- Project library: create, list and delete projects. Data is written atomically, and damaged files are kept rather than hidden.
- Settings with a diagnostics file you can share. It leaves out room data unless you turn that on.
- Hidden Device Lab (triple-tap the version in Settings): tests RoomPlan with mesh and depth, merging, finding a room again, occlusion and frame rate.
- CI builds an unsigned IPA. Releases are published automatically when `VERSION` changes on `main`.
