# Installing SpaceDraft

The `.ipa` is unsigned. A sideloading tool signs it with your free Apple ID. Checked against the SideStore and LiveContainer docs on 2027-01-01.

**Three rules that protect your projects**
- **Deleting the app, or its data folder in LiveContainer, deletes your projects.**
- **Stay with one method and one Apple ID.** Another method or ID will probably start with an empty library.
- **Back up first.** Settings > Back Up All Projects, and save the file outside the app. Restore it from the same place.

## A. LiveContainer (already set up)

1. On the iPhone, download `SpaceDraft-….ipa` from [Releases](../../../releases/latest).
2. Open LiveContainer, tap **+** and choose the file.
3. Tap SpaceDraft to run it.

**Updating:** add the new `.ipa` the same way. If LiveContainer asks, **replace** the existing app and keep its data. Don't delete the old one first.

If the app misbehaves, hold its card > Settings and try **Spoof SDK Version** (if it looks old-fashioned) or **Fix File Picker** (if imports fail).

Features iOS ties to an installed app, such as opening files from the Files app and Shortcuts, may not work inside LiveContainer.

## B. LiveContainer + SideStore from scratch

Needs a computer once.

1. On the computer, install [iloader](https://github.com/nab138/iloader). On Windows, also install iTunes from Apple.
2. Connect the iPhone, tap **Trust**, open iloader and sign in with your Apple ID.
3. Choose **LiveContainer + SideStore**.
4. On the iPhone: Settings > General > VPN & Device Management > your Apple ID > **Trust**.
5. Settings > Privacy & Security > **Developer Mode** > on. The phone restarts.
6. Set up the local VPN that SideStore needs. Its [prerequisites page](https://docs.sidestore.io/docs/installation/prerequisites) gives the current steps using WireGuard.
7. Open LiveContainer, tap the SideStore button (top left), sign in, and with the VPN on tap **My Apps > Refresh All**.
8. Back in LiveContainer: Settings > **Import Certificate from SideStore**.
9. Continue with section A.

**If you already have LocalDevVPN, don't delete it.** It was removed from the App Store, so you can't simply download it again.

## C. Sideloadly (from a computer)

1. Install [Sideloadly](https://sideloadly.io) on Windows or macOS and connect the iPhone.
2. Drag in the `.ipa`, enter your Apple ID and press Start.
3. Trust the developer and turn on Developer Mode, as in B4 and B5.

## Every 7 days

Free signing expires after 7 days. Turn on the VPN and use **Refresh All** in SideStore. Your projects stay. If it has already expired, refresh anyway; don't delete anything.

## Problems

| Message | Fix |
|---|---|
| "Untrusted Developer" | Step B4 |
| "Developer Mode required" | Step B5 |
| App won't open after a week | Refresh in SideStore |
| Refresh fails | Check that the VPN is on and you're on Wi-Fi |
| "Maximum number of apps" | Free accounts allow 3 sideloaded apps. Apps inside LiveContainer don't count |
| LiveContainer: "Certificate not found" | In SideStore's settings, export the signing certificate, then import it in LiveContainer's settings |
