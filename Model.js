.pragma library

var MAX_TEXT_LEN = 120
var MAX_NAME_LEN = 64
var MAX_DROP_FILES = 64
var MAX_PHOTOS = 4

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
  if (!device) return { active: false, kind: "", urgent: false, glyph: "\u{F0950}", icon: "phoneOff", labelKey: "", customLabel: "" }
  if (activeCall && activeCall.id) {
    var ringingCall = activeCall.ringing === true || activeCall.state === "ringing"
    return {
      active: true,
      kind: "call",
      urgent: ringingCall,
      glyph: "\u{F03F6}",
      icon: "call",
      labelKey: "live.call",
      customLabel: shortCallerLabel(activeCall)
    }
  }
  if (device.ringing === true) {
    return { active: true, kind: "ringing", urgent: true, glyph: "\u{F009E}", icon: "find", labelKey: "live.ringing", customLabel: "" }
  }
  if (session) {
    if (isPhaseActive(session.screen)) {
      return { active: true, kind: "mirror", urgent: false, glyph: "\u{F0989}", icon: "mirror", labelKey: "live.mirror", customLabel: "" }
    }
    if (isPhaseActive(session.webcam)) {
      return { active: true, kind: "webcam", urgent: false, glyph: "\u{F0567}", icon: "webcam", labelKey: "live.webcam", customLabel: "" }
    }
    if (isPhaseActive(session.phone_audio)) {
      return { active: true, kind: "audio", urgent: false, glyph: "\u{F0952}", icon: "audio", labelKey: "live.audio", customLabel: "" }
    }
    if (isPhaseActive(session.pc_audio)) {
      return { active: true, kind: "speaker", urgent: false, glyph: "\u{F057E}", icon: "audio", labelKey: "live.speaker", customLabel: "" }
    }
    if (isPhaseActive(session.watch)) {
      return { active: true, kind: "watch", urgent: false, glyph: "\u{F0118}", icon: "play", labelKey: "live.watch", customLabel: "" }
    }
  }
  return { active: false, kind: "", urgent: false, glyph: "\u{F011C}", icon: "phone", labelKey: "", customLabel: "" }
}

function nextRingerMode(current) {
  if (current === "ring") return "vibrate"
  if (current === "vibrate") return "silent"
  return "ring"
}

// Preserved for API/test compatibility; also used to inspect enabled capabilities.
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

// Concept A Phone toggles row: DND, Ringer, Light, Find (only allowed controls + Find).
function buildPhoneToggles(device, apiLevel) {
  var out = []
  if (!device || device.online !== true) return out

  var cAllowed = (device.controls && device.controls.allowed) || {}
  var cState = (device.controls && device.controls.state) || {}

  if (apiLevel >= 2) {
    if (cAllowed.dnd) {
      out.push({
        id: "dnd",
        kind: "toggle",
        icon: "dnd",
        labelKey: "ctrl.dnd",
        tipKey: "ctrl.dndTip",
        active: cState.dnd === true,
        urgent: false
      })
    }
    if (cAllowed.ringer) {
      var mode = cState.ringer === "vibrate" || cState.ringer === "silent" ? cState.ringer : "ring"
      out.push({
        id: "ringer",
        kind: "ringer",
        mode: mode,
        icon: mode === "silent" ? "silent" : (mode === "vibrate" ? "vibrate" : "ring"),
        labelKey: "ctrl.ringer." + mode,
        tipKey: "ctrl.ringerTip",
        active: mode !== "ring",
        urgent: false
      })
    }
    if (cAllowed.flashlight) {
      out.push({
        id: "flashlight",
        kind: "toggle",
        icon: "light",
        labelKey: "ctrl.light",
        tipKey: "ctrl.flashTip",
        active: cState.flashlight === true,
        urgent: false
      })
    }
  }

  out.push({
    id: "find",
    kind: "find",
    icon: "find",
    labelKey: "ctrl.find",
    tipKey: "ctrl.findTip",
    active: device.ringing === true,
    urgent: device.ringing === true
  })

  return out
}

// Two-way audio bridge state: Off | To PC (phone_audio) | To Phone (pc_audio).
function audioRoutingState(session, apiLevel) {
  if (!session || apiLevel < 2) {
    return { available: false, canToPc: false, canToPhone: false, mode: "off", asking: false }
  }
  var allowed = session.allowed || {}
  var toPcActive = isPhaseActive(session.phone_audio)
  var toPhoneActive = isPhaseActive(session.pc_audio)
  var canToPc = allowed.phone_audio === true || toPcActive
  var canToPhone = allowed.pc_audio === true || toPhoneActive
  var mode = toPcActive ? "to_pc" : (toPhoneActive ? "to_phone" : "off")
  var asking = session.phone_audio === "asking" || session.pc_audio === "asking"
  return {
    available: canToPc || canToPhone,
    canToPc: canToPc,
    canToPhone: canToPhone,
    mode: mode,
    asking: asking
  }
}

function deviceVolumePercent(device) {
  if (!device || !device.controls || !device.controls.state) return -1
  var vol = device.controls.state.volume
  if (typeof vol !== "number" || !isFinite(vol)) return -1
  return Math.max(0, Math.min(100, Math.round(vol)))
}

function extractOtpFromNotifications(notifications, nowSec, maxAgeSec) {
  if (!Array.isArray(notifications) || notifications.length === 0) return null
  var now = typeof nowSec === "number" && isFinite(nowSec) ? nowSec : Math.floor(Date.now() / 1000)
  var limitAge = typeof maxAgeSec === "number" && maxAgeSec > 0 ? maxAgeSec : 300
  var keywordRe = /\b(code|otp|verif(?:y|ication)|passcode|pin|2fa|one[- ]time|login|sign[- ]?in|security|confirm(?:ation)?|token|auth)\b/i
  var codeRe = /(?:^|[^0-9A-Za-z])(\d{3}[\s-]\d{3}|\d{4,8})(?=$|[^0-9A-Za-z])/g

  for (var i = 0; i < notifications.length; i++) {
    var n = notifications[i]
    if (!n || typeof n !== "object") continue
    var ts = typeof n.timestamp === "number" ? n.timestamp : (typeof n.timestampMs === "number" ? Math.floor(n.timestampMs / 1000) : 0)
    if (ts > 0 && now - ts > limitAge) continue
    if (ts > now + 120) continue
    var combined = sanitizePlain((n.title || "") + " " + (n.text || "") + " " + (n.sub || ""), 240)
    if (!combined || !keywordRe.test(combined)) continue
    codeRe.lastIndex = 0
    var match
    while ((match = codeRe.exec(combined)) !== null) {
      var rawDigits = match[1].replace(/[\s-]/g, "")
      if (rawDigits.length < 4 || rawDigits.length > 8) continue
      // Skip obvious 4-digit calendar years unless 6+ digits.
      if (rawDigits.length === 4 && /^19\d\d|20\d\d$/.test(rawDigits)) continue
      return {
        code: rawDigits,
        formatted: rawDigits.length === 6 ? (rawDigits.slice(0, 3) + " " + rawDigits.slice(3)) : rawDigits,
        appName: sanitizePlain(n.appName || n.title || "", 24),
        timestamp: ts
      }
    }
  }
  return null
}

function normalizePhotos(items) {
  var out = []
  if (!Array.isArray(items)) return out
  var cap = Math.min(items.length, MAX_PHOTOS)
  for (var i = 0; i < cap; i++) {
    var item = items[i]
    if (!item || typeof item.id !== "string" || item.id.length === 0) continue
    var thumb = typeof item.thumbnailPath === "string" ? item.thumbnailPath.trim() : ""
    if (thumb.indexOf("/") !== 0 || thumb.indexOf("\u0000") !== -1 || thumb.indexOf("/../") !== -1) {
      thumb = ""
    }
    out.push({
      id: item.id,
      title: sanitizePlain(item.title || "", 48),
      thumbnailPath: thumb,
      isVideo: typeof item.duration === "number" && item.duration > 0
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
