# Dynamic Island for Mac

A native macOS app that turns the MacBook notch into a Dynamic Island: a black shape that grows out of the notch, shows live information, and shrinks back.

This is an independent project, not affiliated with or endorsed by Apple.

## Features

- **Apple Music:** artwork, progress, seeking, and playback controls
- **Battery:** alerts when you plug in or unplug, and at 20% and 10%
- **Timers:** presets or a custom time, with several running at once
- **Several activities at once:** extra ones split off as small bubbles
- **Settings:** turn each feature on or off, hide in full screen, and open at login

## Requirements

- A MacBook with a notch
- macOS 27 or later
- Xcode 27 with an Apple Development certificate (a free Apple Account works)

## Build and install

1. Sign in to Xcode with your Apple Account.
2. Create `Config/Local.xcconfig` with your own team ID. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   ```

3. Run the installer from the project folder:

   ```bash
   ./install.sh
   ```

It builds the app, puts it in `~/Applications`, and opens it. An older copy there is replaced.

To work on the app instead, open `DynamicIsland.xcodeproj` in Xcode and press Run.

## Using it

| Action | Result |
|---|---|
| Hover over an activity | Opens it after a short delay |
| Click an activity | Opens it right away |
| Click the empty notch | Opens the timer panel |
| Swipe sideways with two fingers | Hides an activity or dismisses an alert |
| Control-click | Opens a menu with Hide, Settings, and Quit |

## Privacy

The app has no accounts or analytics and contains no networking code. macOS asks for permission to control Music; the other features work without it.

## Code layout

- `App`: launch, menu bar item, and settings
- `Window`: the panel over the notch and pointer handling
- `Engine`: which activity or alert to show, with no UI code
- `Island`: the shape, its motion, and its layouts
- `Features`: Music, Battery, and Timer
- `Debug`: a simulator window, in debug builds only

## License

[MIT](LICENSE)
