<div align="center">

# omarchy-nectarlink

**Continuity Control Center for [NectarLink](https://github.com/thtbee/nectarlink) on Omarchy 4.**
Follows your active Omarchy theme, accent color, rounded corners, and font live.

[![License: MIT](https://img.shields.io/badge/license-MIT-4b575f.svg)](LICENSE)
[![Omarchy 4](https://img.shields.io/badge/Omarchy-4%20Plugin-8a7fe8.svg)](#install)

<br />

<img src="docs/hero.png" alt="omarchy-nectarlink Continuity Control Center in Solitude Light and Nyx Dark Omarchy themes" width="100%" />

</div>

<br />

## Live Bar States

Always glanceable on the Omarchy bar — battery level, low-battery warning, 1-click 2FA code copy, active sessions, incoming calls, and drag-and-drop file send.

<img src="docs/bar-states.png" alt="Omarchy bar widget states in light and dark themes" width="100%" />

<br />

## Highlights

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/feature-webcam.png" alt="Inline live phone webcam preview with centered glass control pill" width="100%" />
      <p align="center">
        <strong>Inline Webcam Preview</strong><br />
        <sub>Live virtual camera feed right inside the popover with Flip, Phone Light, Hide, and Stop. Binds strictly to NectarLink's virtual camera.</sub>
      </p>
    </td>
    <td width="50%" valign="top">
      <img src="docs/feature-calls-photos.png" alt="Incoming call controls, 1-click 2FA code copy, and expanded recent phone photos" width="100%" />
      <p align="center">
        <strong>Calls, 1-Click 2FA &amp; Recent Photos</strong><br />
        <sub>Answer or decline calls, copy verification codes in one click, and pull recent photos or videos straight to your PC.</sub>
      </p>
    </td>
  </tr>
</table>

<br />

## Install

```bash
omarchy plugin add https://github.com/Assem130/omarchy-nectarlink.git --enable
omarchy bar put assem.nectarlink --after omarchy.bluetooth
```

**Requirements:**
- Omarchy 4 (`omarchy-shell`) and [NectarLink](https://github.com/thtbee/nectarlink) desktop app (`0.1.7+` for full API v2 support).
- In NectarLink, enable **Settings › Connection › Local automation API** (and **Notifications and messages** right below it for calls and 1-click 2FA codes).
- Optional: `qt6-multimedia` for the inline webcam viewfinder (falls back to a compact webcam bar without it).

> [!TIP]
> If you keep NectarLink minimized to the tray and want to avoid a duplicate tray icon, hide `Nectarlink` in your `omarchy.tray` widget settings inside `~/.config/omarchy/shell.json`.

## Settings

Configure per-widget options in `~/.config/omarchy/shell.json` or with `omarchy bar set`:

| Option | Default | What it controls |
| --- | --- | --- |
| `showBattery` | `true` | Show the phone battery percentage next to the bar icon. |
| `showLivePill` | `true` | Replace the battery readout with a live pill during calls, mirroring, webcam, audio, or ringing. |
| `showOtpPill` | `true` | Show a temporary 1-click copy pill on the bar when a 2FA code arrives. |
| `showWebcamPreview` | `true` | Expand the live webcam viewfinder inside the popover while Phone Webcam is active. |
| `hideWhenOffline` | `false` | Hide the widget from the bar while the phone is offline instead of dimming it. |

## Shortcuts &amp; Interactions

| Where | Action |
| --- | --- |
| **Bar icon** | Left-click opens popover (or copies active 2FA pill) · Middle-click toggles Webcam · Right-click refreshes · Drop files to send |
| **Keyboard** | Arrow keys move · `Enter` runs · `Esc` closes · `m` Mirror · `c` Webcam · `s` Send files · `f` Find phone · `y` Copy 2FA · `r` Refresh · `o` Open app |
| **Popover tiles** | Right-click **Webcam** to snap a photo · Right-click **Send** to push clipboard · Drop files directly onto **Send** |

<details>
<summary><strong>IPC commands &amp; optional Hyprland rules</strong></summary>

### IPC

```bash
omarchy-shell assem.nectarlink toggle
omarchy-shell assem.nectarlink mirror
omarchy-shell assem.nectarlink webcam
omarchy-shell assem.nectarlink photo
omarchy-shell assem.nectarlink scan
omarchy-shell assem.nectarlink ring
omarchy-shell assem.nectarlink sendFiles
omarchy-shell assem.nectarlink sendClipboard
omarchy-shell assem.nectarlink sendPath "/path/to/file.png"
omarchy-shell assem.nectarlink copyOtp
omarchy-shell assem.nectarlink refresh
```

### Hyprland keybind &amp; floating mirror windows

In `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Phone (NectarLink)", { panel = "assem.nectarlink" })
```

In `~/.config/hypr/hyprland.lua`:

```lua
o.window({ class = "^(nectarlink|nectarlink-desktop)$", title = "^.+ · .+$" }, {
  float = true,
  move = { "(monitor_w-window_w-28)", "((monitor_h-window_h)/2)" },
  keep_aspect_ratio = true,
  ["hyprbars:no_bar"] = true,
})
```

</details>

<details>
<summary><strong>How it works &amp; local development</strong></summary>

Reads the local bearer token and port from `$XDG_DATA_HOME/Nectarlink/api-token.json` and talks only to `127.0.0.1` over `XMLHttpRequest`. No external hosts, no background daemon — polls loopback every 15 seconds while idle or every 2 seconds while open or streaming.

```bash
node tests/model.test.mjs
omarchy plugin validate .
omarchy agent look plugin . --set previewMode=true --set previewBattery=12
omarchy agent look plugin . --set previewMode=true --set previewOtpCode=482910
```

</details>

---

<sub>Unofficial community plugin compatible with NectarLink; not affiliated with or endorsed by the NectarLink project. MIT License — see [LICENSE](LICENSE).</sub>
