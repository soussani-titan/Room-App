# Device checklist: 0.4.0

If you have time for only one thing, do the home scan below. The Device Lab (end of this page) still matters for AR.

## New in 0.4.0: furniture (10 minutes)

Use your scanned home, or **+** > Two-Bedroom Apartment.

1. Tap the sofa at the top. Does the catalog scroll smoothly while the pictures appear? Search "Samsung", then open **Filters** > Fits in a Space.
2. Add a sofa, a TV unit and a TV. Does each land somewhere sensible?
3. In **3D**, tap the sofa, then drag it along a wall and into a corner. **Does it follow your finger, and is the jump to the wall too strong or too weak?** Turn it with two fingers: does the view stay still while you do?
4. On the **Plan**, drag a table between two walls and read the distances. Check one with your tape. Turn the table with the round handle.
5. Tap a width and enter the size of something you own. Change a color.
6. On the plan, move a wall that has furniture against it. Does the furniture come along? Undo.
7. **Walk Through** a furnished room. **Is it still smooth?** Do the sizes feel right?

Report: steps 3 and 7 above all, and anything from your home that is missing in the catalog.

## New in 0.3.1: whole homes (15 minutes)

Do this after the home scan and the tape measures below.

1. In your scanned home, rename a room and move one wall. Then **Rooms** > another room > **Scan Again**. Scan it and tap Finish. **Is your change still there, and does the new room fit its neighbours?**
2. Look at the scan quality of each room (tap a room on the plan). Does "Fair" or "Poor" match the rooms you found hard to scan? The limits are my guess until you tell me.
3. **Plan** > **...** > **Draw Balcony**. Drag a rectangle beside an outside wall. Does it snap to the wall? Set its railing height.
4. In **3D**, tap the walking person. Walk with the stick while looking around with the other thumb. **Do both work at the same time?** Can you get through every door? Is it smooth, and is it bright enough?
5. Tap a room on the plan > **Walls From Inside**, and go around the room with the arrows.
6. **...** > **Versions** > Save This Version, change something, and go back.
7. In the library, hold a project > **Share Project File** > Save to Files. Delete the project, then **+** > **Open File**. In LiveContainer, opening the file from Files itself probably won't start the app; **Open File** should work.

Report: steps 1, 2 and 4 above all.

## New in 0.3.0: correct the plan (10 minutes)

You need a tape measure. If you have no scan yet, do the home scan below first, or try this on a demo home.

1. Open your home and tap **Plan**. Is every room there, and do the walls look right?
2. Tap a wall, tap the line with its room's name, and enter what your tape says. **Write down the scan's number first**: that difference is the most useful thing you can report.
3. Do this for one long and one short side of two rooms, and for one inside wall's thickness at a door.
4. Open **...** > **Tape Measures**. What does it say the scan was off by?
5. Tap a wall, then drag it. Does it follow your finger, and can you hit what you aim at? Undo.
6. Tap a room and set **Walls** under Still to Be Added to 2 cm. Turn on **...** > **Finished Sizes**. Do the lengths shrink?
7. Use the ruler between two walls.

Report: the pairs of numbers from step 2, the answer from step 4, and anything that was hard to hit with a finger.

## New in 0.2.1: scan your home (15 minutes)

Before you start: lights on, inside doors open, phone charged and not hot.

1. **+** > New Home, name it, then **Scan Home**. Allow the camera.
2. Scan the first room slowly, keeping the corners of floor and ceiling in view. Is the camera picture smooth, and do white lines appear on the walls?
3. Walk through the doorway into the next room. About one step later the phone should start a new room by itself. **Did it start too early, too late, or not at all?**
4. Scan at least three rooms, including one you reach through the hallway. Does the small floor plan at the bottom grow correctly?
5. In the middle of a room, lock the phone for ten seconds. Unlock, tap **Continue** and look around a finished room. Does it find its position?
6. **Finish**. Is the floor plan right? Note anything listed under Worth Checking.
7. **Open Home**. Measure two room lengths and one inside wall's thickness with a tape, and write down both numbers next to the app's room areas.
8. Close the app fully, reopen the project and tap **Add Rooms**. Does it find its position again?

Report: what you noted above, plus Settings > Prepare Diagnostics. The file contains no floor plan unless you turn that on.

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
