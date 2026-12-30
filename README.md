<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# DisplayBar

Control your displays from the Mac menu bar: resolution, refresh rate,
brightness, rotation and arrangement. Only resolutions that match the panel's
real pixels are offered, so nothing looks stretched.

[README in Korean](README.ko.md)

<p align="center"><img src="docs/menubar.png" width="360" alt="The DisplayBar panel"></p>

## Features

- **Resolution**: buttons for a few good sizes, and a slider for all of them.
- **Refresh rate**: a button for each rate. The ones the resolution doesn't have
  are dimmed. Your choice is kept when you change resolution, where it's
  available.
- **★** marks the sharpest resolution and the fastest refresh rate.
- **Brightness**: the backlight of the Mac's screen and of monitors that answer
  over DDC/CI. Other monitors have their picture dimmed while the app runs.
- **Brightness keys**: the keyboard's keys can control the external monitor the
  pointer is on. Turn it on in Settings.
- **Input language**: the menu bar icon's screen can fill in while you type Korean,
  in place of the Mac's input menu. Turn it on in Settings.
- **Rotation**, for external monitors.
- **Mirror**: pick, for each display, whose picture it shows. The others stay as
  they are.
- **Arrangement**: drag displays into place on the map, make one the main
  display. **Arrange…** opens Displays in System Settings.
- **Presets**: the bookmark at the bottom saves every display's resolution,
  refresh rate and brightness under a name, and applies them in one go.
- **Undo** shows for 15 seconds after a change of resolution, refresh rate or
  position, or after a preset.

## Install

Requires macOS 14 Sonoma or later on Apple silicon.

### Download

1. Download `DisplayBar-<version>.zip` from [Releases](../../releases) and move
   `DisplayBar.app` to Applications.
2. Open it. The app isn't notarized by Apple, so macOS blocks it the first time:
   click **Done**, then open **System Settings › Privacy & Security** and click
   **Open Anyway**.
3. For the brightness keys, turn them on in Settings and allow DisplayBar under
   **Accessibility** when asked.

### Or build it yourself

You need the Command Line Tools (`xcode-select --install`) or Xcode, with
Swift 6 or later.

```sh
git clone https://github.com/m0joonKim/DisplayBar.git
cd DisplayBar
scripts/build-app.sh
rm -rf /Applications/DisplayBar.app   # an older copy, if any
mv dist/DisplayBar.app /Applications/
open /Applications/DisplayBar.app
```

## Command line

`displayctl` is inside the app, in `Contents/MacOS`. Name a display by its number
or part of its name.

```sh
displayctl list
displayctl modes DELL
displayctl set DELL 1920x1080 60
displayctl brightness DELL 50
displayctl rotate DELL 90
displayctl main DELL
displayctl mirror LG DELL      # the LG shows the DELL's picture; off to stop
displayctl mirror on           # all show the main one's; off to stop
```

## How it works

Resolutions, mirroring and positions use macOS's public CoreGraphics functions.
Brightness and rotation have no public API, so DisplayBar uses the private ones
in IOKit, DisplayServices and MonitorPanel. A macOS update may break those.

The app is signed ad hoc and identified by its bundle identifier alone, so that
the Accessibility permission survives an update. Another app using the same
identifier would pass as DisplayBar.

## ZEUSLAP monitors

The 3840×2400 (16:10) ZEUSLAP reports its size as 53×30 cm, about 16:9, and
macOS then offers sizes of the wrong shape. DisplayBar goes by the pixels.

`Resources/Overrides` has a display override that appears to be what gives this
monitor a long list of HiDPI sizes. It was written by BetterDisplay. To use it,
run this and restart:

```sh
sudo mkdir -p /Library/Displays/Contents/Resources/Overrides
sudo cp -R Resources/Overrides/DisplayVendorID-4a8b /Library/Displays/Contents/Resources/Overrides/
```

## Made with Claude Code

DisplayBar was written with [Claude Code](https://claude.com/claude-code).

## License

[MIT](LICENSE)
