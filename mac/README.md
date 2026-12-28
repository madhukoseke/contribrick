# Contribrick for the Mac notch (prototype)

Click the notch, and today's wall drops down out of it. This is an experiment to find out whether the game is fun on a Mac. It isn't released.

```bash
./build-app.sh
open "build/Contribrick Notch.app"
```

It needs macOS 26 or later and Xcode. The app is signed for the Mac that built it.

| Action | Input |
| --- | --- |
| Open | Click the notch, or the grid icon in the menu bar |
| Steer | Move the mouse |
| Launch | Click or `Space` |
| Pull the ball back | `Space` |
| Pause | `Esc`. Press it again to close |
| Quit | Right-click the menu bar icon |

Clicking anywhere else pauses the game and puts it away. On a Mac without a notch, use the menu bar icon.

## What it leaves out

Every game is for fun: there is no scored daily try, and nothing is saved. There is also no sound, sharing, GitHub sign-in or opening at login.

## How it is built

- The rules come from `../ios/GameCore`.
- `Sources/ContribrickNotch/Shared` holds links to the drawing files in `../ios/App`. `UIKitNames.swift` gives them the few UIKit names they need on a Mac.
- `MacSession.swift` copies its timing from the iPhone's `GameSession`. If this app stays, both should share it.

Run the tests with `swift test`. To watch the game play itself, run `./build-app.sh debug`, then open the app with `--args -demo YES`.

## Where this stopped

Set aside in December 2026, working but not finished. If you pick it up again:

- Check a real click on the notch, how the mouse feels, full-screen apps and an external display. None of these has been confirmed.
- Opening the app while it was already in front used to close the panel at once. `windowDidResignKey` in `NotchController.swift` now handles that, but it has had little testing.
- The app was never signed for other Macs or prepared for release.
