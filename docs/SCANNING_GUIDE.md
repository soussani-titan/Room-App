# Scanning guide

How to get a good scan of a home. About 10 minutes for 60 m².

The tips marked **Apple** come from [Apple's own advice](https://developer.apple.com/videos/play/wwdc2022/10127/) for RoomPlan, the scanner in the iPhone. The others follow from how SpaceDraft works. They have not been compared on a real phone yet.

## Before you start

1. Turn on the lights. In the evening, turn on all of them. The camera needs at least the light of a living room at night. (**Apple**: 50 lux or more)
2. Open the curtains, or the scanner doesn't see the windows. (**Apple**)
3. Open the inside doors you will walk through. Close the front door, balcony doors and wardrobes, so that nothing outside the home is scanned. (**Apple**)
4. Clear the way, so that you can walk along with the phone and not look at your feet.
5. Charge the phone and take it out of a thick case. Scanning makes it hot.

## Each room

1. Start in a corner or at the door. Hold the phone upright and stand 1 to 3 m away from what you point at.
2. Go around the room once, slowly. Let the picture run along where walls meet the **floor**, then the **ceiling**. That is where the sizes come from.
3. Point at every door and window for a moment.
4. Walk past each piece of furniture once, and look at its front and one side. One view from the front gives a wrong depth.
5. Look at the line **Found**. If a wall or a wardrobe is missing, point there again.
6. Stay below four minutes per room. Long scans heat the phone and drain the battery. (**Apple**: at most 5 minutes)

## From room to room

- Walk through the doorway slowly and keep the phone pointing forward. The next room starts by itself. If it doesn't, tap **Next Room**.
- Scan everything in one go. Rooms from one scan line up with each other.
- A room came out badly? **Rooms**, choose it, **Scan Again**. The others stay as they are.
- After a pause, go back to where you stopped. The phone has to recognize the place.

## Open kitchens, hallways without a door

Scan spaces that flow into each other **as one room**, and don't tap **Next Room** between them. The app divides them into areas with a dashed line. Drag the line to where you want it. If there is none, tap the room on the plan, then **Divide Room**.

Scanned separately, both rooms would contain part of the other one.

## What the scanner can't do

| Thing | What happens | What to do |
|---|---|---|
| Large mirrors, glass walls | Hard to measure (**Apple**). Can look like a room behind, or like nothing | Cover big mirrors with a sheet, or correct the wall on the plan |
| Very dark surfaces | Hard to measure (**Apple**) | Look at them from several sides |
| Plain white walls without anything on them | The phone loses its position | Keep a door, window or corner in the picture |
| Rooms larger than about 9 x 9 m | Less accurate (**Apple**) | Scan them in two parts |
| Very high ceilings | Can be out of reach (**Apple**) | Measure the height and enter it |
| Curved walls | Drawn straight | Correct them on the plan |
| Stepped or slanted furniture | Every piece becomes one box | Nothing; choose the closest piece |
| Piano, washing machine in a cupboard, unusual pieces | Called cabinet or table, or not found | Card of the piece, **...**, **Change to Something Else** |
| Outside walls | Their thickness is a guess of 30 cm | Enter it if you know it |
| Pipes, cables, sockets | Not seen | Never drill by this plan |

## Afterwards

1. Compare the plan with the home: number of rooms, doors, windows.
2. Measure one long and one short side of every room you want to furnish, and enter them. This helps more than a second scan. See [ACCURACY.md](ACCURACY.md).
3. Look at the scan quality on the card of each room, and scan the poor ones again.

## If something goes wrong

- **"No Rooms Found"**: the scan is kept. Tap **Continue Scan** to have it processed again.
- **A room was lost**: the orange text says why. Under 5 seconds is too short, and without walls there is no room.
- **The phone is too hot**: let it cool down. Finished rooms are saved.
- Anything else: **Settings**, **Share Diagnostics**. Your home's layout is only in it if you switch that on. Never post it on GitHub.
