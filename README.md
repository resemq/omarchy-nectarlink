# omarchy-nectarlink

Unofficial Omarchy 4 bar widget and popover for [NectarLink](https://github.com/thtbee/nectarlink).

![NectarLink widget and popover on the Omarchy bar](docs/preview.png)

## What it does

- Shows phone connection state and battery percentage on the Omarchy bar. Highlights the icon and percentage in the theme's urgent color at 15% or lower when unplugged.
- Replaces the bar battery text with a compact pill while a call, screen mirror, phone webcam, phone audio stream, or Find Phone ring is active, or when a recent 2FA verification code arrives (click once on the bar to copy it with `wl-copy`).
- Accepts files dragged onto either the bar icon or the popover's Send tile and sends them to the paired phone through NectarLink's local API.
- Opens a keyboard-navigable Continuity Control Center popover with an AirBuddy-style battery ring header, an asymmetric Continuity bento (`Mirror`, `Webcam` with quick Photo and Document Scan buttons, and `Send` with quick Clipboard send), a compact `Phone` section (`DND`, `Ring`/`Vibe`/`Mute`, `Light`, `Find`, live phone volume, and two-way `Audio` routing: `Off` / `To PC` / `To Phone`), and a collapsible `Recent & Alerts` drawer for recent phone photos and 1-click verification codes.
- Expands a live inline webcam preview inside the popover whenever Phone Webcam is active (bound strictly to NectarLink's own virtual camera, never the laptop webcam) with a centered translucent control pill for Flip, Phone Light, Hide Preview, and Stop. Collapsing hides the preview while keeping the camera streaming.
- Expands a contextual call strip with Answer, Decline, or End buttons while a call is ringing or active, and a compact `Continue on Phone` handoff row when Play on Phone is available. Both collapse to zero height when idle.
- Follows the active Omarchy theme, accent color, rounded theme corners, and font live.

## Requirements

- Omarchy 4 with `omarchy-shell` (Quickshell).
- [NectarLink](https://github.com/thtbee/nectarlink) desktop app (`0.1.7` or newer for full local API level 2 support; `0.1.6` works with basic status, send, ring, photo, and scan).
- In NectarLink desktop settings, turn on **Settings > Connection > Local automation API**.
- Optional: turn on **Notifications and messages** right below Local automation API to enable the live call strip, Answer/Decline/End controls, and 1-click 2FA code copy.
- Optional: `qt6-multimedia` enables the live inline webcam viewfinder inside the popover (without it, the popover falls back to a compact webcam status bar with a Stop button).

## Install

```bash
omarchy plugin add https://github.com/Assem130/omarchy-nectarlink.git --enable
```

To place it next to Bluetooth on the right side of the bar:

```bash
omarchy bar put assem.nectarlink --after omarchy.bluetooth
```

If you keep NectarLink minimized to the tray and want to avoid a duplicate tray icon, hide `Nectarlink` in your `omarchy.tray` widget settings inside `~/.config/omarchy/shell.json`.

## Settings

Configure per-widget options in `~/.config/omarchy/shell.json` or with `omarchy bar set`:

| Option | Type | Default | Behavior |
| --- | --- | --- | --- |
| `showBattery` | boolean | `true` | Show the phone battery percentage next to the bar icon. |
| `showLivePill` | boolean | `true` | Show the highlighted pill for active calls, mirroring, webcam, audio, or ringing. |
| `showOtpPill` | boolean | `true` | Show a temporary 1-click copy pill on the bar when a 2FA code arrives. |
| `showWebcamPreview` | boolean | `true` | Show the inline live webcam viewfinder inside the popover while Phone Webcam is active. |
| `hideWhenOffline` | boolean | `false` | Hide the widget from the bar while the phone is offline instead of dimming the icon. |

## Optional Hyprland setup

Bind a hotkey to toggle the popover in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Phone (NectarLink)", { panel = "assem.nectarlink" })
```

Float mirrored screens, floating phone app windows, and the Continuity Camera preview along the right edge of the screen in `~/.config/hypr/hyprland.lua` while keeping the main NectarLink window tiled:

```lua
o.window({ class = "^(nectarlink|nectarlink-desktop)$", title = "^.+ · .+$" }, {
  float = true,
  move = { "(monitor_w-window_w-28)", "((monitor_h-window_h)/2)" },
  keep_aspect_ratio = true,
  ["hyprbars:no_bar"] = true,
})
```

## Controls and shortcuts

- **Bar icon.** Left-click toggles the popover, middle-click toggles Phone Webcam (or starts NectarLink if stopped), right-click refreshes (or opens NectarLink when disconnected). Drag files onto the bar icon to send them.
- **Popover keyboard navigation.** Arrow keys move across tiles, quick controls, and footer; `Enter` activates the focused item; `Esc` closes the popover.
- **Single-key shortcuts while open.** `m` toggles Mirror, `c` toggles Webcam, `s` opens the file picker, `f` toggles Find Phone, `y` copies the latest 2FA code, `r` refreshes, `o` opens the NectarLink desktop app.

## IPC

The widget exposes `ShellIpc` methods under `assem.nectarlink` for keybindings and launcher integrations:

```bash
omarchy-shell assem.nectarlink toggle
omarchy-shell assem.nectarlink mirror
omarchy-shell assem.nectarlink webcam
omarchy-shell assem.nectarlink scan
omarchy-shell assem.nectarlink photo
omarchy-shell assem.nectarlink ring
omarchy-shell assem.nectarlink sendFiles
omarchy-shell assem.nectarlink sendClipboard
omarchy-shell assem.nectarlink sendPath "/path/to/file.png"
omarchy-shell assem.nectarlink copyOtp
omarchy-shell assem.nectarlink refresh
```

## How it talks to NectarLink

The plugin reads the bearer token and port from `$XDG_DATA_HOME/Nectarlink/api-token.json` (default `~/.local/share/Nectarlink/api-token.json`) and sends requests only to `127.0.0.1` over `XMLHttpRequest`. It never calls external hosts, runs no background helper process, and polls loopback every 15 seconds while idle or every 2 seconds while the popover is open or a live session is active.

## Development and checks

```bash
node tests/model.test.mjs
omarchy plugin validate .
omarchy agent look plugin . --set previewMode=true --set previewBattery=12
omarchy agent look plugin . --set previewMode=true --set previewIncomingCall=true
```

## Disclaimer

This is an unofficial community plugin compatible with NectarLink. It is not affiliated with, endorsed by, or maintained by the NectarLink project.

## License

MIT. See [LICENSE](LICENSE).
