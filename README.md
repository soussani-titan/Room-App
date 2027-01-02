# SpaceDraft

Scan your home with an iPhone's LiDAR, then design it in 3D and AR. Free, offline, no account.

**Status: early development.** Version 0.5 scans a home room by room, corrects it with your tape measurements, and lets you edit the walls and furnish it on the plan, in 3D and in the real room through the camera. It plans fitted kitchens, furniture built to measure, paint, tiles and floors, checks that doors open and ways are wide enough, and exports plans, lists and 3D models. See [the plan](docs/PLAN.md).

- **Install:** download the `.ipa` from [Releases](../../releases/latest), then follow [INSTALL.md](docs/INSTALL.md)
- **Needs:** an iPhone with LiDAR and iOS 26 or later
- **Scan well:** [SCANNING_GUIDE.md](docs/SCANNING_GUIDE.md), and [ACCURACY.md](docs/ACCURACY.md) for what to expect
- **How it's built:** [ARCHITECTURE.md](docs/ARCHITECTURE.md), [DECISIONS.md](docs/DECISIONS.md)

Dimensions come from a phone scan and are estimates. Measure on site before ordering anything custom-made.

## Development

Pure logic builds anywhere Swift runs:

```bash
swift test --package-path Packages/Core
```

The app needs Xcode 26.6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). `xcodegen generate` creates the project. CI builds the unsigned `.ipa` on every pull request.

**Never attach a diagnostics file that includes a scan to a public issue.** It contains the layout of your home.
