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

console.log("All Model.js safety and behavior tests passed.")
