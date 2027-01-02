# SpaceDraft

Scan your home with an iPhone's LiDAR, then design it in 3D and AR. Free, offline, no account.

**Status: before 1.0.** It works, but has been tried on one phone only. See [the plan](docs/PLAN.md).

- **Scan** a home room by room, and correct it with your tape measurements
- **Design** on the plan, in 3D and in the real room through the camera: 389 pieces, fitted kitchens, bathrooms, furniture built to measure, stairs, paint, tiles and floors, sockets and pipes. Or let it furnish a room for you
- **Check** that doors open, ways are wide enough and a piece fits before you buy it
- **See it** in a walkthrough with sun and lamps, in pictures with real light and in a video tour
- **Share** plans, lists and 3D models, or the whole home as one web page

- **Install:** download the `.ipa` from [Releases](../../releases/latest), then follow [INSTALL.md](docs/INSTALL.md)
- **Needs:** an iPhone with LiDAR and iOS 26 or later
- **Scan well:** [SCANNING_GUIDE.md](docs/SCANNING_GUIDE.md), and [ACCURACY.md](docs/ACCURACY.md) for what to expect
- **What you can place:** [CATALOG.md](docs/CATALOG.md), and how to add to it
- **How it's built:** [ARCHITECTURE.md](docs/ARCHITECTURE.md), [DECISIONS.md](docs/DECISIONS.md)

Dimensions come from a phone scan and are estimates. Measure on site before ordering anything custom-made.

## Development

Pure logic builds anywhere Swift runs:

```bash
swift test --package-path Packages/Core
```

The app needs Xcode 26.6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). `xcodegen generate` creates the project. CI builds the unsigned `.ipa` on every pull request.

**Never attach a diagnostics file that includes a scan to a public issue.** It contains the layout of your home.
