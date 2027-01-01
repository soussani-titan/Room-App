# Device checklist: 0.2.0

**If you haven't run the Device Lab yet, do that first** (second half of this page). Its results decide how scanning is built.

## New in 0.2.0 (5 minutes)

1. Install over 0.1.0 without deleting it. If you made "Keep me", is it still there?
2. **+** > Two-Bedroom Apartment. Circle with one finger, slide with two, pinch to zoom. Is it smooth? Does any gesture feel backwards?
3. Circle all the way round. Do walls disappear when they should?
4. **+** > Two-Floor House, and switch floors.
5. Rename a room, then close the app immediately from the app switcher. Reopen: is the new name there?
6. Settings > Back Up All Projects > Save Backup, to Files. Delete a project, then Restore From Backup and choose that file. **This matters most inside LiveContainer**, where file pickers can fail. If nothing happens, turn on **Fix File Picker** in the app's LiveContainer settings and try again.

## Device Lab (15 minutes)

 Run it in LiveContainer, since that is your install. You need two rooms joined by a doorway.

**Setup**
1. Install the IPA and open SpaceDraft. Create a project called "Keep me".
2. Settings > triple-tap **Version** > **Device Lab**. Check that RoomPlan and LiDAR mesh say **Yes**.

**Scan**
3. **Scan Test** > Start Room 1. Allow the camera. Walk the walls slowly for 1-2 minutes, then Finish Room.
4. Without closing the screen, walk through the doorway and Start Room 2. Finish it, then **Merge Rooms**.

**AR**
5. **Occlusion Test**: place the box, step so a wall edge or object is in front of it, then have someone walk in front. Set the two switches to what you saw and save.
6. Close the app fully. Reopen it, and in the room you scanned last, run **Find My Room Again**. Repeat tomorrow if you can.

**Speed**
7. Run both frame-rate tests. Each takes about 8 seconds.

**Report back**
8. Settings > Prepare Diagnostics > Share, and attach the file here in chat.
   - "Include my lab scan" is off by default. Turning it on helps a lot, because Apple doesn't document the scan format, but it contains your home's layout. Send it only in this private chat, never on GitHub.
9. Tell me: did anything crash, was the 3D preview right, and did the two rooms line up?
10. After your next weekly refresh, is "Keep me" still there?

If the camera never appears in LiveContainer, say so and stop. That result alone decides how we install from now on.
