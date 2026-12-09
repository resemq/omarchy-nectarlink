.pragma library

var MAX_TEXT_LEN = 120
var MAX_NAME_LEN = 64
var MAX_DROP_FILES = 64

function sanitizePlain(value, maxLen) {
  var limit = maxLen > 0 ? maxLen : MAX_TEXT_LEN
  var s = value === undefined || value === null ? "" : String(value)
  s = s.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim()
  if (s.length > limit) s = s.slice(0, limit - 1) + "…"
  return s
}

// Neutralizes markup-shaped characters before handing dynamic strings to
// Omarchy-owned sinks whose internal Text format the plugin cannot force
// (such as WidgetButton.tooltipText).
function neutralizeMarkup(value, maxLen) {
  var s = sanitizePlain(value, maxLen)
  return s
    .replace(/&/g, "＆")
    .replace(/</g, "‹")
    .replace(/>/g, "›")
}

function parseTokenFile(raw) {
  if (!raw || typeof raw !== "string" || raw.length > 4096) return null
  var parsed
  try {
    parsed = JSON.parse(raw)
  } catch (e) {
    return null
  }
  if (!parsed || typeof parsed !== "object") return null
  var port = Number(parsed.port)
  var token = typeof parsed.token === "string" ? parsed.token.trim() : ""
  if (!isFinite(port) || Math.floor(port) !== port || port < 1024 || port > 65535) return null
  if (!/^[0-9a-fA-F]{16,256}$/.test(token)) return null
  return { port: port, token: token }
}

function pickDevice(devices, preferredId) {
  if (!Array.isArray(devices) || devices.length === 0) return null
  var i
  if (preferredId) {
    for (i = 0; i < devices.length; i++) {
      if (devices[i] && devices[i].id === preferredId) return devices[i]
    }
  }
  for (i = 0; i < devices.length; i++) {
    if (devices[i] && devices[i].online === true) return devices[i]
  }
  return devices[0]
}

function findSession(sessions, deviceId) {
  if (!Array.isArray(sessions) || !deviceId) return null
  for (var i = 0; i < sessions.length; i++) {
    if (sessions[i] && sessions[i].id === deviceId) return sessions[i]
  }
  return null
}

function linkKey(link) {
  switch (String(link || "offline")) {
  case "lan": return "link.lan"
  case "usb": return "link.usb"
  case "usbnet": return "link.usbnet"
  case "relay": return "link.relay"
  case "bluetooth": return "link.bluetooth"
  case "connecting": return "link.connecting"
  default: return "link.offline"
  }
}

function isPhaseActive(phase) {
  return phase === "showing" || phase === "streaming" || phase === "playing"
    || phase === "watching" || phase === "enabled" || phase === "asking"
}

function shortCallerLabel(activeCall) {
  if (!activeCall) return ""
  var raw = sanitizePlain(activeCall.name || activeCall.number || "", 24)
  if (!raw) return ""
  var first = raw.split(" ")[0]
  return first.length > 10 ? first.slice(0, 9) + "…" : first
}

function liveActivity(device, session, activeCall) {
  if (!device) return { active: false, kind: "", urgent: false, glyph: "\u{F0950}", labelKey: "", customLabel: "" }
  if (activeCall && activeCall.id) {
    var ringingCall = activeCall.ringing === true || activeCall.state === "ringing"
    return {
      active: true,
      kind: "call",
      urgent: ringingCall,
      glyph: "\u{F03F6}",
      labelKey: "live.call",
      customLabel: shortCallerLabel(activeCall)
    }
  }
  if (device.ringing === true) {
    return { active: true, kind: "ringing", urgent: true, glyph: "\u{F009E}", labelKey: "live.ringing", customLabel: "" }
  }
  if (session) {
    if (isPhaseActive(session.screen)) {
      return { active: true, kind: "mirror", urgent: false, glyph: "\u{F0989}", labelKey: "live.mirror", customLabel: "" }
    }
    if (isPhaseActive(session.webcam)) {
      return { active: true, kind: "webcam", urgent: false, glyph: "\u{F0567}", labelKey: "live.webcam", customLabel: "" }
    }
    if (isPhaseActive(session.phone_audio)) {
      return { active: true, kind: "audio", urgent: false, glyph: "\u{F0952}", labelKey: "live.audio", customLabel: "" }
    }
    if (isPhaseActive(session.pc_audio)) {
      return { active: true, kind: "speaker", urgent: false, glyph: "\u{F057E}", labelKey: "live.speaker", customLabel: "" }
    }
    if (isPhaseActive(session.watch)) {
      return { active: true, kind: "watch", urgent: false, glyph: "\u{F0118}", labelKey: "live.watch", customLabel: "" }
    }
  }
  return { active: false, kind: "", urgent: false, glyph: "\u{F011C}", labelKey: "", customLabel: "" }
}

function nextRingerMode(current) {
  if (current === "ring") return "vibrate"
  if (current === "vibrate") return "silent"
  return "ring"
}

function buildQuickControls(device, session, apiLevel) {
  var out = []
  if (!device || device.online !== true) return out

  out.push({
    id: "scan",
    kind: "scan",
    glyph: "\u{F0624}",
    labelKey: "ctrl.scan",
    tipKey: "ctrl.scanTip",
    active: false
  })

  if (apiLevel < 2) return out

  var sAllowed = (session && session.allowed) || {}
  var cAllowed = (device.controls && device.controls.allowed) || {}
  var cState = (device.controls && device.controls.state) || {}

  if (sAllowed.phone_audio || isPhaseActive(session && session.phone_audio)) {
    out.push({
      id: "phone_audio",
      kind: "session",
      glyph: "\u{F0952}",
      labelKey: "ctrl.audio",
      tipKey: "ctrl.audioTip",
      active: isPhaseActive(session && session.phone_audio),
      asking: session && session.phone_audio === "asking"
    })
  }
  if (cAllowed.dnd) {
    out.push({
      id: "dnd",
      kind: "toggle",
      glyph: "\u{F0376}",
      labelKey: "ctrl.dnd",
      tipKey: "ctrl.dndTip",
      active: cState.dnd === true
    })
  }
  if (cAllowed.ringer) {
    var mode = cState.ringer === "vibrate" || cState.ringer === "silent" ? cState.ringer : "ring"
    out.push({
      id: "ringer",
      kind: "ringer",
      mode: mode,
      glyph: mode === "silent" ? "\u{F0581}" : (mode === "vibrate" ? "\u{F0566}" : "\u{F057E}"),
      labelKey: "ctrl.ringer." + mode,
      tipKey: "ctrl.ringerTip",
      active: mode !== "ring"
    })
  }
  if (cAllowed.flashlight) {
    out.push({
      id: "flashlight",
      kind: "toggle",
      glyph: "\u{F0244}",
      labelKey: "ctrl.flash",
      tipKey: "ctrl.flashTip",
      active: cState.flashlight === true
    })
  }
  return out
}

function makeRequestId(seq) {
  var rand = Math.floor(Math.random() * 0xffffff).toString(16)
  var ts = Date.now().toString(16)
  var id = "nl-" + ts + "-" + String(seq || 0) + "-" + rand
  return id.replace(/[^a-zA-Z0-9-]/g, "").slice(0, 64)
}

function decodeDropUrls(urls) {
  var files = []
  if (!urls || !urls.length) return files
  var cap = Math.min(urls.length, MAX_DROP_FILES)
  for (var i = 0; i < cap; i++) {
    var raw = String(urls[i] || "").trim()
    if (raw.indexOf("file://") !== 0) continue
    var stripped = raw.substring(7)
    if (stripped.indexOf("localhost/") === 0) stripped = stripped.substring(9)
    if (stripped.indexOf("/") !== 0) continue
    try {
      var decoded = decodeURIComponent(stripped)
      if (decoded.length > 0 && decoded.indexOf("\u0000") === -1) files.push(decoded)
    } catch (e) {
      // Skip malformed URI
    }
  }
  return files
}
