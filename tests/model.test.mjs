import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"

const modelPath = path.resolve(path.dirname(new URL(import.meta.url).pathname), "../Model.js")
const raw = fs.readFileSync(modelPath, "utf8").replace(/^\s*\.pragma\s+library\s*\n/, "")
const ctx = {}
vm.runInNewContext(raw, ctx)

// Markup neutralization for shared sinks like WidgetButton.tooltipText & PanelToolTip
const hostile = '<img src="https://example.invalid/t"> <b>Pixel\n9</b> & "test"'
const safe = ctx.neutralizeMarkup(hostile, 80)
assert.equal(safe.includes("<"), false, "must strip/replace <")
assert.equal(safe.includes(">"), false, "must strip/replace >")
assert.equal(safe.includes("&"), false, "must strip/replace &")
assert.equal(safe.includes("\n"), false, "must flatten control chars")

// Token file parsing & strict bounds
assert.equal(ctx.parseTokenFile(""), null)
assert.equal(ctx.parseTokenFile('{"port": 80, "token": "abcdef0123456789"}'), null)
assert.equal(ctx.parseTokenFile('{"port": 53320, "token": "not-hex-token!"}'), null)
assert.deepEqual(
  JSON.parse(JSON.stringify(ctx.parseTokenFile('{"port": 53320, "token": "0123456789abcdef0123456789abcdef"}'))),
  { port: 53320, token: "0123456789abcdef0123456789abcdef" }
)

// Live activity priority: active call > ringing > mirror > webcam > phone_audio
const dev = { id: "d1", online: true, ringing: false }
assert.equal(ctx.liveActivity(dev, { screen: "showing", webcam: "streaming" }, { id: "c1", ringing: true, name: "Sam Ali" }).kind, "call")
assert.equal(ctx.liveActivity(dev, { screen: "showing" }, { id: "c1", ringing: true, name: "Sam Ali" }).customLabel, "Sam")
assert.equal(ctx.liveActivity({ ...dev, ringing: true }, { screen: "showing" }, null).kind, "ringing")
assert.equal(ctx.liveActivity(dev, { screen: "showing", webcam: "streaming" }, null).kind, "mirror")
assert.equal(ctx.liveActivity(dev, { screen: "off", webcam: "streaming" }, null).kind, "webcam")
assert.equal(ctx.liveActivity(dev, { screen: "off", webcam: "off" }, null).active, false)

// Quick controls: Scan always available when connected; v2 adds phone-allowed controls
const v1Controls = ctx.buildQuickControls({ online: true, controls: { allowed: { dnd: true } } }, { allowed: { webcam: true } }, 1)
assert.deepEqual(Array.from(v1Controls.map((c) => c.id)), ["scan"])
const v2Controls = ctx.buildQuickControls(
  { online: true, controls: { allowed: { dnd: true, flashlight: true, ringer: true, wifi: false }, state: { dnd: true, ringer: "vibrate", flashlight: false } } },
  { allowed: { webcam: true, phone_audio: true }, webcam: "off", phone_audio: "playing" },
  2
)
assert.deepEqual(Array.from(v2Controls.map((c) => c.id)), ["scan", "phone_audio", "dnd", "ringer", "flashlight"])
assert.equal(v2Controls.find((c) => c.id === "dnd").active, true)
assert.equal(v2Controls.find((c) => c.id === "phone_audio").active, true)

// Request ID generation format (16-128 alnum + dashes)
const reqId = ctx.makeRequestId(7)
assert.match(reqId, /^[a-zA-Z0-9-]{16,128}$/)

// AirDrop file:// drop URI decoding
assert.deepEqual(
  JSON.parse(JSON.stringify(ctx.decodeDropUrls(["file:///home/user/My%20Photo.png", "https://example.com/nope", "file://localhost/tmp/a.txt"]))),
  ["/home/user/My Photo.png", "/tmp/a.txt"]
)

// Phone toggles: dynamic capabilities + Find always available when connected
const v1Toggles = ctx.buildPhoneToggles({ online: true, ringing: false }, 1)
assert.deepEqual(Array.from(v1Toggles.map((t) => t.id)), ["find"])
const v2Toggles = ctx.buildPhoneToggles(
  { online: true, ringing: true, controls: { allowed: { dnd: true, ringer: true, flashlight: true }, state: { dnd: true, ringer: "silent", flashlight: false } } },
  2
)
assert.deepEqual(Array.from(v2Toggles.map((t) => t.id)), ["dnd", "ringer", "flashlight", "find"])
assert.equal(v2Toggles.find((t) => t.id === "ringer").icon, "silent")
assert.equal(v2Toggles.find((t) => t.id === "find").urgent, true)

// Two-way audio routing state
assert.equal(ctx.audioRoutingState(null, 2).available, false)
const audioToPc = ctx.audioRoutingState({ allowed: { phone_audio: true, pc_audio: true }, phone_audio: "playing", pc_audio: "off" }, 2)
assert.equal(audioToPc.available, true)
assert.equal(audioToPc.mode, "to_pc")
const audioToPhone = ctx.audioRoutingState({ allowed: { phone_audio: true, pc_audio: true }, phone_audio: "off", pc_audio: "enabled" }, 2)
assert.equal(audioToPhone.mode, "to_phone")

// Device volume telemetry bounds
assert.equal(ctx.deviceVolumePercent({ controls: { state: { volume: 49.4 } } }), 49)
assert.equal(ctx.deviceVolumePercent({ controls: { state: {} } }), -1)

// OTP code extraction: matches fresh verification codes, ignores stale/non-OTP/years
const nowSec = 1_800_000_000
const otp = ctx.extractOtpFromNotifications([
  { appName: "Messages", title: "Bank", text: "Your verification code is 482 910", timestamp: nowSec - 20 }
], nowSec, 300)
assert.equal(otp.code, "482910")
assert.equal(otp.formatted, "482 910")
assert.equal(
  ctx.extractOtpFromNotifications([
    { appName: "Calendar", title: "Meeting", text: "Room 2026 budget review", timestamp: nowSec - 10 }
  ], nowSec, 300),
  null
)
assert.equal(
  ctx.extractOtpFromNotifications([
    { appName: "Messages", title: "Bank", text: "Your login code is 123456", timestamp: nowSec - 600 }
  ], nowSec, 300),
  null
)

// Recent photos normalization & path traversal safety
const normPhotos = ctx.normalizePhotos([
  { id: "p1", title: "IMG_001.jpg", thumbnailPath: "/home/assem/.local/share/Nectarlink/cache/p1.jpg", duration: 0 },
  { id: "p2", title: "bad", thumbnailPath: "/tmp/../etc/passwd", duration: 12 },
  { id: "", title: "missing id", thumbnailPath: "/tmp/x.jpg" }
])
assert.equal(normPhotos.length, 2)
assert.equal(normPhotos[0].thumbnailPath, "/home/assem/.local/share/Nectarlink/cache/p1.jpg")
assert.equal(normPhotos[1].thumbnailPath, "")
assert.equal(normPhotos[1].isVideo, true)

console.log("All Model.js safety and behavior tests passed.")
