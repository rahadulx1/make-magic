# Make Magic

A tiny (~260 KB) macOS menu-bar app that makes any regular PC keyboard behave like an Apple Magic Keyboard. It only remaps non-Apple keyboards and leaves Apple keyboards alone.

## Key map

| Key | Becomes |
|-----|---------|
| Win | Option |
| Alt | Command |
| F1  | Lock screen |
| F2  | F12 |
| F3  | Mission Control |
| F4  | Apps (Launchpad) |
| F5  | Cmd + R |
| F6  | Area screenshot (Cmd + Shift + 4) |
| F7  | Previous track |
| F8  | Play / Pause |
| F9  | Next track |
| F10 | Mute |
| F11 | Volume down |
| F12 | Volume up |

## Install

1. Download `Make-Magic.zip` from [Releases](../../releases), unzip it and move **Make Magic.app** to `/Applications`.
2. The app is not notarized, so on first launch right-click it and choose **Open**. If macOS still blocks it, run `xattr -dr com.apple.quarantine "/Applications/Make Magic.app"`.
3. Grant **Accessibility** access when asked (System Settings → Privacy & Security → Accessibility).
4. Use the keyboard icon in the menu bar to turn it on or off and to enable **Launch at Login**.

Requires macOS 13 or later. Works on Apple Silicon and Intel.

## How it works

- **Modifier swap, F2 → F12 and media keys:** macOS's built-in HID key remapping (`hidutil` `UserKeyMapping`), applied per device to non-Apple keyboards only. It's re-applied when a keyboard is connected or the Mac wakes, and removed when you turn the app off or quit.
- **F1, F3–F6:** first remapped to F13–F17, then a small event tap turns those into the actions above.

Note: while the app is on, the plain F1–F12 keys aren't available on remapped keyboards.

## Build from source

```sh
./build.sh   # outputs build/Make Magic.app
```
