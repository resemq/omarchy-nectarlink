import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "assem.nectarlink"
  ipcTarget: "assem.nectarlink"
  manageIpc: false

  // --- Preview overrides (used by `omarchy agent look plugin --set ...`) ---
  property bool previewMode: false
  property bool previewRunning: true
  property bool previewApiEnabled: true
  property bool previewConnected: true
  property string previewDeviceName: "Pixel 9"
  property int previewBattery: 82
  property bool previewCharging: false
  property int previewFullInMinutes: 0
  property string previewLink: "lan"
  property string previewLiveKind: ""
  property bool previewWatchAllowed: false
  property bool previewIncomingCall: false

  // --- Settings from shell.json ---
  readonly property bool showBattery: setting("showBattery", true)
  readonly property bool showLivePill: setting("showLivePill", true)
  readonly property bool hideWhenOffline: setting("hideWhenOffline", false)

  // --- Theme tokens ---
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool vertical: bar ? bar.vertical : false

  // --- Runtime state ---
  readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/Nectarlink"
  readonly property string tokenPath: dataDir + "/api-token.json"
  // Static shell snippet: resolves nectarlink-desktop from PATH first (honoring
  // local wrappers), falling back to /opt/nectarlink/nectarlink-desktop.
  readonly property string desktopExecScript: 'bin=$(command -v nectarlink-desktop || { [ -x /opt/nectarlink/nectarlink-desktop ] && printf %s /opt/nectarlink/nectarlink-desktop; }); [ -n "$bin" ] || exit 1; mode=$1; shift; if [ "$mode" = "uwsm" ] && command -v uwsm-app >/dev/null 2>&1; then exec uwsm-app -- "$bin" "$@"; else exec "$bin" "$@"; fi'

  property var tokenInfo: null
  property bool appReachable: false
  property int apiLevel: 1
  property bool privateMessages: false
  property var devicesList: []
  property var sessionsList: []
  property var activeCallObj: null
  property bool callControlAllowed: false
  property string selectedDeviceId: ""
  property bool requestInFlight: false
  property int actionSeq: 0

  // Inline feedback banner inside the popover
  property string feedbackText: ""
  property bool feedbackIsError: false

  // Single unified cursor for mouse + keyboard navigation
  property string focusSection: "tiles"
  property int selectedIndex: 0
  property bool cursorActive: false

  // --- Effective state (real or previewMode) ---
  readonly property var activeDevice: {
    if (previewMode) {
      if (!previewRunning || !previewApiEnabled) return null
      return {
        id: "preview-device",
        name: previewDeviceName,
        online: previewConnected,
        link: previewConnected ? previewLink : "offline",
        appWindowsAllowed: true,
        battery: previewConnected && previewBattery >= 0
          ? { level: previewBattery, charging: previewCharging, fullInMinutes: previewFullInMinutes > 0 ? previewFullInMinutes : null }
          : null,
        ringing: previewLiveKind === "ringing",
        controls: {
          allowed: { dnd: true, flashlight: true, ringer: true },
          state: { dnd: false, flashlight: false, ringer: "ring" }
        }
      }
    }
    return Model.pickDevice(devicesList, selectedDeviceId)
  }

  readonly property var activeSession: {
    if (previewMode) {
      if (!previewRunning || !previewApiEnabled || !previewConnected) return null
      return {
        id: "preview-device",
        allowed: { screen: true, webcam: true, phone_audio: true, pc_audio: true, watch: previewWatchAllowed },
        screen: previewLiveKind === "mirror" ? "showing" : "off",
        webcam: previewLiveKind === "webcam" ? "streaming" : "off",
        phone_audio: previewLiveKind === "audio" ? "playing" : "off",
        pc_audio: previewLiveKind === "speaker" ? "enabled" : "off",
        watch: previewLiveKind === "watch" ? "watching" : "off"
      }
    }
    return activeDevice ? Model.findSession(sessionsList, activeDevice.id) : null
  }

  readonly property var activeCall: {
    if (previewMode) {
      return previewIncomingCall
        ? { id: "preview-call", state: "ringing", ringing: true, incoming: true, name: "Sam", number: "+31 6 1234 5678" }
        : null
    }
    return connected ? activeCallObj : null
  }

  readonly property bool effectiveCallControlAllowed: previewMode ? true : callControlAllowed
  readonly property int effectiveApiLevel: previewMode ? 2 : apiLevel
  readonly property bool hasToken: previewMode ? (previewRunning && previewApiEnabled) : (tokenInfo !== null)
  readonly property bool serviceOnline: previewMode ? (previewRunning && previewApiEnabled) : (hasToken && appReachable)
  readonly property bool connected: serviceOnline && activeDevice !== null && activeDevice.online === true
  readonly property string deviceDisplayName: activeDevice ? Model.sanitizePlain(activeDevice.name, Model.MAX_NAME_LEN) : strings.t("app.name")
  readonly property int batteryLevel: activeDevice && activeDevice.battery && typeof activeDevice.battery.level === "number"
    ? Math.max(0, Math.min(100, Math.round(activeDevice.battery.level))) : -1
  readonly property bool batteryCharging: activeDevice && activeDevice.battery && activeDevice.battery.charging === true
  readonly property bool isLowBattery: connected && batteryLevel >= 0 && batteryLevel <= 15 && !batteryCharging
  readonly property int fullInMinutes: activeDevice && activeDevice.battery && typeof activeDevice.battery.fullInMinutes === "number"
    ? Math.max(0, Math.round(activeDevice.battery.fullInMinutes)) : 0
  readonly property string linkLabelText: activeDevice ? strings.t(Model.linkKey(activeDevice.link)) : strings.t("status.offline")

  readonly property var liveInfo: Model.liveActivity(connected ? activeDevice : null, connected ? activeSession : null, activeCall)
  readonly property bool showingLivePill: showLivePill && liveInfo.active
  readonly property var quickControls: Model.buildQuickControls(activeDevice, activeSession, effectiveApiLevel)
  readonly property bool watchActive: activeSession !== null && Model.isPhaseActive(activeSession.watch)
  readonly property bool watchAvailable: connected && activeSession !== null && (watchActive || (activeSession.allowed && activeSession.allowed.watch === true))
  readonly property bool mirrorAllowed: connected && effectiveApiLevel >= 2 && activeSession !== null && (Model.isPhaseActive(activeSession.screen) || (activeSession.allowed && activeSession.allowed.screen === true))
  readonly property bool mirrorActive: connected && activeSession !== null && Model.isPhaseActive(activeSession.screen)
  readonly property bool mirrorAsking: connected && activeSession !== null && activeSession.screen === "asking"
  readonly property bool webcamAllowed: connected && effectiveApiLevel >= 2 && activeSession !== null && (Model.isPhaseActive(activeSession.webcam) || (activeSession.allowed && activeSession.allowed.webcam === true))
  readonly property bool webcamActive: connected && activeSession !== null && Model.isPhaseActive(activeSession.webcam)
  readonly property bool webcamAsking: connected && activeSession !== null && activeSession.webcam === "asking"
  readonly property bool ringingActive: connected && activeDevice !== null && activeDevice.ringing === true

  readonly property string barGlyph: {
    if (dropZone.containsDrag) return "\u{F048A}"
    if (showingLivePill) return liveInfo.glyph
    if (!connected) return "\u{F0950}"
    if (batteryCharging) return "\u{F1397}"
    return "\u{F011C}"
  }

  readonly property string barText: {
    if (dropZone.containsDrag) return strings.t("bar.drop")
    if (showingLivePill) return liveInfo.customLabel !== "" ? liveInfo.customLabel : strings.t(liveInfo.labelKey)
    if (connected && showBattery && batteryLevel >= 0) return Commons.I18n.formatNumber(batteryLevel) + "%"
    return ""
  }

  readonly property string barTooltip: {
    var safeName = Model.neutralizeMarkup(deviceDisplayName, Model.MAX_NAME_LEN)
    if (dropZone.containsDrag) return strings.t("bar.tooltipDrop").arg(safeName)
    if (!serviceOnline) {
      return hasToken ? strings.t("bar.tooltipNotRunning") : strings.t("bar.tooltipApiOff")
    }
    if (!connected) return strings.t("bar.tooltipOffline").arg(safeName)
    var safeLink = Model.neutralizeMarkup(linkLabelText, 32)
    if (batteryLevel >= 0) {
      return strings.t("bar.tooltipConnectedBattery")
        .arg(safeName)
        .arg(safeLink)
        .arg(Commons.I18n.formatNumber(batteryLevel))
    }
    return strings.t("bar.tooltipConnected").arg(safeName).arg(safeLink)
  }

  readonly property bool barVisible: !hideWhenOffline || connected || showingLivePill || dropZone.containsDrag || opened

  visible: barVisible
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: visible ? button.implicitHeight : 0

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Native silent file picker (avoids waking the main NectarLink window)
  FileDialog {
    id: sendFileDialog
    fileMode: FileDialog.OpenFiles
    title: strings.t("dialog.sendFiles").arg(root.deviceDisplayName)
    onAccepted: {
      var paths = Model.decodeDropUrls(selectedFiles)
      if (paths.length > 0) root.sendDroppedFiles(paths)
    }
  }

  // --- Watch api-token.json ---
  FileView {
    id: tokenFile
    path: root.previewMode ? "" : root.tokenPath
    watchChanges: true
    onLoaded: {
      root.tokenInfo = Model.parseTokenFile(text())
      if (root.tokenInfo) root.refresh()
      else root.clearConnectionState()
    }
    onLoadFailed: {
      root.tokenInfo = null
      root.clearConnectionState()
    }
    onFileChanged: reload()
  }

  Timer {
    id: tokenProbeTimer
    interval: 6000
    repeat: true
    running: !root.previewMode && !root.hasToken
    onTriggered: tokenFile.reload()
  }

  // Calm adaptive refresh while NectarLink is running:
  // - 2s when popover is open or a live session / call / ring is active
  // - 15s when idle and closed (in-process loopback XHR, zero subprocesses)
  Timer {
    id: pollTimer
    interval: (root.opened || root.liveInfo.active) ? 2000 : 15000
    repeat: true
    running: !root.previewMode && root.hasToken
    onTriggered: root.refresh()
  }

  Timer {
    id: settleTimer
    interval: 550
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    id: feedbackTimer
    interval: 3400
    repeat: false
    onTriggered: {
      root.feedbackText = ""
      root.feedbackIsError = false
    }
  }

  onOpenedChanged: {
    if (opened) {
      cursorActive = false
      focusSection = connected ? "tiles" : "primary"
      selectedIndex = 0
      if (!previewMode) {
        tokenFile.reload()
        refresh()
      }
    }
  }

  Component.onCompleted: {
    if (!previewMode) {
      tokenFile.reload()
    }
  }

  function clearConnectionState() {
    appReachable = false
    devicesList = []
    sessionsList = []
    activeCallObj = null
  }

  function showFeedback(text, isError) {
    feedbackText = Model.sanitizePlain(text, 96)
    feedbackIsError = !!isError
    feedbackTimer.restart()
  }

  function notifyDesktop(summary, body) {
    if (previewMode) return
    Quickshell.execDetached([
      "omarchy-notification-send",
      Model.neutralizeMarkup(summary, 64),
      Model.neutralizeMarkup(body, 140)
    ])
  }

  function apiRequest(method, path, bodyObj, onDone) {
    if (previewMode || !tokenInfo) {
      if (onDone) onDone(false, null, 0)
      return
    }
    var xhr = new XMLHttpRequest()
    var url = "http://127.0.0.1:" + tokenInfo.port + path
    var settled = false
    function finish(ok, data, status) {
      if (settled) return
      settled = true
      if (onDone) onDone(ok, data, status)
    }
    xhr.open(method, url)
    xhr.setRequestHeader("Authorization", "Bearer " + tokenInfo.token)
    if (bodyObj !== null && bodyObj !== undefined) {
      xhr.setRequestHeader("Content-Type", "application/json")
    }
    xhr.timeout = 4500
    xhr.onreadystatechange = function() {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      var parsed = null
      if (xhr.responseText && xhr.responseText.length < 524288) {
        try { parsed = JSON.parse(xhr.responseText) } catch (e) { parsed = null }
      }
      var ok = xhr.status >= 200 && xhr.status < 300 && parsed && parsed.ok === true
      finish(ok, parsed, xhr.status)
    }
    xhr.ontimeout = function() { finish(false, null, 0) }
    xhr.onerror = function() { finish(false, null, 0) }
    xhr.onabort = function() { finish(false, null, 0) }
    try {
      xhr.send(bodyObj !== null && bodyObj !== undefined ? JSON.stringify(bodyObj) : null)
    } catch (e) {
      finish(false, null, 0)
    }
  }

  function refresh() {
    if (previewMode) return
    if (!tokenInfo) {
      tokenFile.reload()
      return
    }
    if (requestInFlight) return
    requestInFlight = true
    apiRequest("GET", "/v1/devices", null, function(ok, data, status) {
      requestInFlight = false
      if (!ok || !data) {
        if (status === 401) {
          tokenFile.reload()
        } else if (status === 0) {
          appReachable = false
        }
        return
      }
      appReachable = true
      apiLevel = typeof data.api === "number" ? data.api : 1
      privateMessages = data.privateMessages === true
      devicesList = Array.isArray(data.devices) ? data.devices.slice(0, 16) : []

      var dev = Model.pickDevice(devicesList, selectedDeviceId)
      if (apiLevel >= 2 && devicesList.length > 0) {
        fetchSessions()
        if (privateMessages && dev && dev.online === true) {
          fetchActiveCall(dev.id)
        } else {
          activeCallObj = null
        }
      } else {
        sessionsList = []
        activeCallObj = null
      }
    })
  }

  function fetchSessions() {
    apiRequest("GET", "/v1/sessions", null, function(ok, data) {
      if (ok && data && Array.isArray(data.devices)) {
        sessionsList = data.devices.slice(0, 16)
      }
    })
  }

  function fetchActiveCall(deviceId) {
    if (!deviceId) return
    apiRequest("POST", "/v1/page", { device: deviceId, page: "calls", limit: 1 }, function(ok, data) {
      if (ok && data) {
        activeCallObj = data.active && data.active.id ? data.active : null
        callControlAllowed = data.control === true
      }
    })
  }

  function startNectarLink(minimized) {
    if (previewMode) return
    if (serviceOnline && !minimized) {
      Quickshell.execDetached(["sh", "-c", desktopExecScript, "_", "direct"])
      return
    }
    var cmd = minimized
      ? ["sh", "-c", desktopExecScript, "_", "uwsm", "--minimized"]
      : ["sh", "-c", desktopExecScript, "_", "uwsm"]
    Quickshell.execDetached(cmd)
    settleTimer.interval = 1400
    settleTimer.restart()
  }

  function openNectarLinkApp() {
    startNectarLink(false)
    close()
  }

  function runJumpTask(action) {
    if (previewMode) return
    if (action !== "send-clipboard" && action !== "send-files") return
    Quickshell.execDetached(["sh", "-c", desktopExecScript, "_", "direct", "--task", action])
  }

  function patchDeviceLocal(deviceId, mutator) {
    var next = []
    for (var i = 0; i < devicesList.length; i++) {
      var d = devicesList[i]
      if (d && d.id === deviceId) {
        var copy = JSON.parse(JSON.stringify(d))
        mutator(copy)
        next.push(copy)
      } else {
        next.push(d)
      }
    }
    devicesList = next
  }

  function patchSessionLocal(deviceId, mutator) {
    var next = []
    for (var i = 0; i < sessionsList.length; i++) {
      var s = sessionsList[i]
      if (s && s.id === deviceId) {
        var copy = JSON.parse(JSON.stringify(s))
        mutator(copy)
        next.push(copy)
      } else {
        next.push(s)
      }
    }
    sessionsList = next
  }

  function sendPageAction(actionName, extra, onSuccess) {
    if (!connected || !activeDevice) return
    actionSeq += 1
    var body = {
      device: activeDevice.id,
      action: actionName,
      request_id: Model.makeRequestId(actionSeq),
      confirm: true
    }
    if (extra) {
      for (var k in extra) body[k] = extra[k]
    }
    apiRequest("POST", "/v1/page-action", body, function(ok) {
      if (ok) {
        if (onSuccess) onSuccess()
        settleTimer.interval = 550
        settleTimer.restart()
      } else {
        showFeedback(strings.t("feedback.error"), true)
        refresh()
      }
    })
  }

  function handleCallAction(act) {
    if (!activeCall || !activeCall.id) return
    sendPageAction(act, { id: activeCall.id }, function() {
      if (act === "decline") activeCallObj = null
    })
  }

  function toggleMirror() {
    if (!connected || !activeDevice) {
      openNectarLinkApp()
      return
    }
    if (!mirrorAllowed) {
      openNectarLinkApp()
      return
    }
    var devId = activeDevice.id
    var turningOn = !mirrorActive
    patchSessionLocal(devId, function(s) { s.screen = turningOn ? "asking" : "off" })
    apiRequest("POST", "/v1/session", { device: devId, kind: "screen", on: turningOn }, function(ok) {
      if (ok) {
        showFeedback(turningOn
          ? strings.t("feedback.mirrorStart").arg(deviceDisplayName)
          : strings.t("feedback.mirrorStop"), false)
        settleTimer.interval = 500
        settleTimer.restart()
        if (turningOn) close()
      } else {
        showFeedback(strings.t("feedback.error"), true)
        refresh()
      }
    })
  }

  function toggleWebcam() {
    if (!connected || !activeDevice) return
    if (!webcamAllowed) {
      triggerCamera("photo")
      return
    }
    var devId = activeDevice.id
    var turningOn = !webcamActive
    patchSessionLocal(devId, function(s) { s.webcam = turningOn ? "asking" : "off" })
    apiRequest("POST", "/v1/session", { device: devId, kind: "webcam", on: turningOn }, function(ok) {
      if (ok) {
        settleTimer.interval = 500
        settleTimer.restart()
      } else {
        showFeedback(strings.t("feedback.error"), true)
        refresh()
      }
    })
  }

  function triggerCamera(mode) {
    if (!connected || !activeDevice) return
    var m = mode === "scan" ? "scan" : "photo"
    apiRequest("POST", "/v1/camera", { device: activeDevice.id, mode: m }, function(ok) {
      if (ok) {
        var msg = m === "scan"
          ? strings.t("feedback.cameraScan").arg(deviceDisplayName)
          : strings.t("feedback.cameraPhoto").arg(deviceDisplayName)
        if (opened) showFeedback(msg, false)
        else notifyDesktop(strings.t("app.name"), msg)
      } else {
        showFeedback(strings.t("feedback.error"), true)
      }
    })
  }

  function sendFilesDialog() {
    if (!connected) return
    try {
      sendFileDialog.open()
    } catch (e) {
      runJumpTask("send-files")
      close()
    }
  }

  function sendClipboardNow() {
    if (!connected) return
    runJumpTask("send-clipboard")
    showFeedback(strings.t("feedback.clipboardSent").arg(deviceDisplayName), false)
  }

  function sendDroppedFiles(paths) {
    if (!paths || paths.length === 0) return
    if (!connected || !activeDevice) {
      notifyDesktop(strings.t("app.name"), strings.t("status.offline"))
      return
    }
    apiRequest("POST", "/v1/send", { device: activeDevice.id, paths: paths }, function(ok) {
      if (ok) {
        var msg = strings.tn("feedback.filesSent", paths.length)
          .arg(Commons.I18n.formatNumber(paths.length))
          .arg(deviceDisplayName)
        if (opened) showFeedback(msg, false)
        else notifyDesktop(strings.t("app.name"), msg)
      } else {
        notifyDesktop(strings.t("app.name"), strings.t("feedback.error"))
      }
    })
  }

  function toggleRing() {
    if (!connected || !activeDevice) return
    var devId = activeDevice.id
    var turningOn = !ringingActive
    patchDeviceLocal(devId, function(d) { d.ringing = turningOn })
    apiRequest("POST", "/v1/ring", { device: devId, on: turningOn }, function(ok) {
      if (ok) {
        showFeedback(turningOn
          ? strings.t("feedback.ringStart").arg(deviceDisplayName)
          : strings.t("feedback.ringStop"), false)
        settleTimer.interval = 400
        settleTimer.restart()
      } else {
        showFeedback(strings.t("feedback.error"), true)
        refresh()
      }
    })
  }

  function triggerPlayOnPhone() {
    if (!connected || !activeDevice) return
    if (watchActive) {
      apiRequest("POST", "/v1/session", { device: activeDevice.id, kind: "watch", on: false }, function(ok) {
        if (ok) {
          settleTimer.interval = 450
          settleTimer.restart()
        } else {
          showFeedback(strings.t("feedback.error"), true)
        }
      })
      return
    }
    apiRequest("POST", "/v1/play-on-phone", {}, function(ok) {
      if (ok) {
        showFeedback(strings.t("feedback.handoffSent").arg(deviceDisplayName), false)
        settleTimer.interval = 600
        settleTimer.restart()
      } else {
        showFeedback(strings.t("feedback.error"), true)
      }
    })
  }

  function triggerQuickControl(ctrl) {
    if (!ctrl || !connected || !activeDevice) return
    if (ctrl.kind === "scan") {
      triggerCamera("scan")
      return
    }
    var devId = activeDevice.id
    if (ctrl.kind === "session") {
      var turningOn = !ctrl.active
      patchSessionLocal(devId, function(s) { s[ctrl.id] = turningOn ? "asking" : "off" })
      apiRequest("POST", "/v1/session", { device: devId, kind: ctrl.id, on: turningOn }, function(ok) {
        if (ok) {
          settleTimer.interval = 500
          settleTimer.restart()
        } else {
          showFeedback(strings.t("feedback.error"), true)
          refresh()
        }
      })
    } else if (ctrl.kind === "ringer") {
      var next = Model.nextRingerMode(ctrl.mode)
      patchDeviceLocal(devId, function(d) {
        if (!d.controls) d.controls = {}
        if (!d.controls.state) d.controls.state = {}
        d.controls.state.ringer = next
      })
      apiRequest("POST", "/v1/phone-toggle", { device: devId, id: "ringer", mode: next }, function(ok) {
        if (ok) {
          settleTimer.interval = 450
          settleTimer.restart()
        } else {
          showFeedback(strings.t("feedback.error"), true)
          refresh()
        }
      })
    } else if (ctrl.kind === "toggle") {
      var nextOn = !ctrl.active
      patchDeviceLocal(devId, function(d) {
        if (!d.controls) d.controls = {}
        if (!d.controls.state) d.controls.state = {}
        d.controls.state[ctrl.id] = nextOn
      })
      apiRequest("POST", "/v1/phone-toggle", { device: devId, id: ctrl.id, on: nextOn }, function(ok) {
        if (ok) {
          settleTimer.interval = 450
          settleTimer.restart()
        } else {
          showFeedback(strings.t("feedback.error"), true)
          refresh()
        }
      })
    }
  }

  function cycleDevice() {
    if (devicesList.length < 2) return
    var idx = -1
    for (var i = 0; i < devicesList.length; i++) {
      if (activeDevice && devicesList[i].id === activeDevice.id) { idx = i; break }
    }
    var next = devicesList[(idx + 1) % devicesList.length]
    if (next && next.id) {
      selectedDeviceId = next.id
      refresh()
    }
  }

  // --- Keyboard cursor model ---
  function nextSectionAfter(sec) {
    var order = ["tiles"]
    if (quickControls.length > 0) order.push("controls")
    if (watchAvailable) order.push("handoff")
    order.push("footer")
    var idx = order.indexOf(sec)
    return idx >= 0 && idx + 1 < order.length ? order[idx + 1] : sec
  }

  function prevSectionBefore(sec) {
    var order = ["tiles"]
    if (quickControls.length > 0) order.push("controls")
    if (watchAvailable) order.push("handoff")
    order.push("footer")
    var idx = order.indexOf(sec)
    return idx > 0 ? order[idx - 1] : sec
  }

  function moveCursor(dx, dy) {
    cursorActive = true
    if (!connected) {
      focusSection = "primary"
      selectedIndex = 0
      return
    }
    if (focusSection === "tiles") {
      var col = selectedIndex % 2
      var row = Math.floor(selectedIndex / 2)
      if (dx !== 0) {
        col = Math.max(0, Math.min(1, col + dx))
        selectedIndex = row * 2 + col
        return
      }
      if (dy < 0 && row === 1) { selectedIndex = col; return }
      if (dy > 0) {
        if (row === 0) { selectedIndex = 2 + col; return }
        focusSection = nextSectionAfter("tiles")
        selectedIndex = 0
      }
      return
    }
    if (focusSection === "controls") {
      if (dx !== 0) {
        selectedIndex = Math.max(0, Math.min(quickControls.length - 1, selectedIndex + dx))
        return
      }
      if (dy < 0) {
        focusSection = "tiles"
        selectedIndex = selectedIndex > 0 ? 3 : 2
      } else if (dy > 0) {
        focusSection = nextSectionAfter("controls")
        selectedIndex = 0
      }
      return
    }
    if (focusSection === "handoff" || focusSection === "footer") {
      if (dy < 0) {
        var prevSec = prevSectionBefore(focusSection)
        focusSection = prevSec
        selectedIndex = prevSec === "tiles" ? 2 : 0
      } else if (dy > 0) {
        focusSection = nextSectionAfter(focusSection)
        selectedIndex = 0
      }
    }
  }

  function activateCursor() {
    if (!connected) {
      if (!serviceOnline) startNectarLink(true)
      else openNectarLinkApp()
      return
    }
    if (focusSection === "tiles") {
      if (selectedIndex === 0) toggleMirror()
      else if (selectedIndex === 1) toggleWebcam()
      else if (selectedIndex === 2) sendFilesDialog()
      else if (selectedIndex === 3) toggleRing()
    } else if (focusSection === "controls") {
      if (selectedIndex >= 0 && selectedIndex < quickControls.length) {
        triggerQuickControl(quickControls[selectedIndex])
      }
    } else if (focusSection === "handoff") {
      triggerPlayOnPhone()
    } else if (focusSection === "footer") {
      openNectarLinkApp()
    }
  }

  // Shell IPC for hotkeys, launchers, and `omarchy-shell assem.nectarlink <method>`
  ShellIpc {
    target: root.ipcTarget

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function mirror(): void { root.toggleMirror() }
    function webcam(): void { root.toggleWebcam() }
    function camera(): void { root.toggleWebcam() }
    function photo(): void { root.triggerCamera("photo") }
    function scan(): void { root.triggerCamera("scan") }
    function ring(): void { root.toggleRing() }
    function sendFiles(): void { root.sendFilesDialog() }
    function sendClipboard(): void { root.sendClipboardNow() }
    function sendPath(filePath: string): void {
      if (filePath && filePath.length > 0) root.sendDroppedFiles([filePath])
    }
    function refresh(): void { root.refresh() }
  }

  // --- Bar Widget Button ---
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: root.barVisible
    dimmed: !root.connected && !root.showingLivePill && !dropZone.containsDrag
    tooltipText: root.barTooltip
    fixedWidth: root.vertical ? Style.bar.sizeVertical : (barPill.implicitWidth + Style.space(root.showingLivePill || dropZone.containsDrag ? 8 : 6))
    fixedHeight: root.vertical ? (barPill.implicitHeight + Style.space(6)) : -1

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) {
        if (root.connected) root.toggleWebcam()
        else root.startNectarLink(true)
      } else if (mouseButton === Qt.RightButton) {
        if (root.connected) root.refresh()
        else root.openNectarLinkApp()
      } else {
        root.toggle()
      }
    }

    // AirDrop-style file drop directly onto the bar icon
    DropArea {
      id: dropZone
      anchors.fill: parent
      keys: ["text/uri-list"]
      onDropped: function(drop) {
        var paths = Model.decodeDropUrls(drop.urls)
        if (paths.length > 0) root.sendDroppedFiles(paths)
        drop.accept()
      }
    }

    Rectangle {
      id: barPill
      anchors.centerIn: parent
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
      readonly property bool pillHighlighted: root.showingLivePill || dropZone.containsDrag
      color: pillHighlighted
        ? Util.alpha(root.liveInfo.urgent ? root.urgent : root.accent, 0.22)
        : "transparent"
      border.width: pillHighlighted ? 1 : 0
      border.color: pillHighlighted
        ? Util.alpha(root.liveInfo.urgent ? root.urgent : root.accent, 0.65)
        : "transparent"
      implicitWidth: barContent.implicitWidth + (pillHighlighted ? Style.space(10) : Style.space(4))
      implicitHeight: pillHighlighted ? Math.max(barContent.implicitHeight + Style.space(4), Style.space(18)) : barContent.implicitHeight

      Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

      Row {
        id: barContent
        anchors.centerIn: parent
        spacing: Style.space(4)

        readonly property color glyphTint: dropZone.containsDrag
          ? root.accent
          : (root.showingLivePill
            ? (root.liveInfo.urgent ? root.urgent : root.accent)
            : (root.isLowBattery ? root.urgent : button.foreground))

        OpticalGlyph {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.bar.iconCanvas
          height: Style.bar.iconCanvas
          text: root.barGlyph
          fontFamily: root.fontFamily
          fontSize: Style.bar.iconFont
          color: barContent.glyphTint
        }

        Text {
          visible: !root.vertical && root.barText !== ""
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.barText
          color: (barPill.pillHighlighted || root.isLowBattery) ? barContent.glyphTint : button.foreground
          font.family: root.fontFamily
          font.pixelSize: barPill.pillHighlighted ? Style.font.bodySmall : Style.font.body
          font.bold: barPill.pillHighlighted || root.isLowBattery
        }
      }
    }
  }

  // --- Popover Card ---
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    yielding: sendFileDialog.visible
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(348))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: mainColumn.implicitHeight
      anchors.fill: parent

      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dx, dy)
      }
      onActivateRequested: {
        if (!root.cursorActive) root.cursorActive = true
        root.activateCursor()
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        var ch = String(t || "").toLowerCase()
        if (ch === "r") root.refresh()
        else if (ch === "o") root.openNectarLinkApp()
        else if (root.connected) {
          if (ch === "m") root.toggleMirror()
          else if (ch === "c") root.toggleWebcam()
          else if (ch === "s") root.sendFilesDialog()
          else if (ch === "f") root.toggleRing()
        }
      }

      Column {
        id: mainColumn
        width: parent.width
        spacing: Style.space(12)

        // 1. Hero Header
        Item {
          width: parent.width
          implicitHeight: Math.max(heroBadge.height, heroLabels.implicitHeight, battPill.implicitHeight)

          Rectangle {
            id: heroBadge
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(36)
            height: Style.space(36)
            radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(9)) : 0
            color: root.connected ? Style.normalFillFor(root.foreground, root.accent) : "transparent"
            border.width: 1
            border.color: root.connected
              ? Util.alpha(root.foreground, 0.14)
              : Util.alpha(root.foreground, 0.10)

            OpticalGlyph {
              anchors.centerIn: parent
              width: Style.space(20)
              height: Style.space(20)
              text: root.connected ? (root.batteryCharging ? "\u{F1397}" : "\u{F011C}") : "\u{F0950}"
              fontFamily: root.fontFamily
              fontSize: Style.font.iconLarge
              color: root.connected ? root.foreground : root.dim
            }
          }

          Column {
            id: heroLabels
            anchors.left: heroBadge.right
            anchors.leftMargin: Style.space(10)
            anchors.right: battPill.visible ? battPill.left : parent.right
            anchors.rightMargin: battPill.visible ? Style.space(8) : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Row {
              width: parent.width
              spacing: Style.space(6)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(7)
                height: Style.space(7)
                radius: width / 2
                color: root.connected ? root.accent : Util.alpha(root.foreground, 0.28)
              }

              Text {
                width: parent.width - Style.space(14)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.deviceDisplayName
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true

                MouseArea {
                  anchors.fill: parent
                  enabled: root.devicesList.length > 1
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: root.cycleDevice()
                }
              }
            }

            Text {
              width: parent.width
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: {
                if (!root.serviceOnline) {
                  return root.hasToken ? strings.t("status.notRunning") : strings.t("status.apiOff")
                }
                if (!root.activeDevice) return strings.t("status.noPairedPhone")
                if (!root.connected) return strings.t("status.offline")
                var parts = [root.linkLabelText]
                if (root.batteryCharging) {
                  parts.push(strings.t("status.charging"))
                  if (root.fullInMinutes > 0) {
                    parts.push(strings.t("status.fullInMinutes").arg(Commons.I18n.formatNumber(root.fullInMinutes)))
                  }
                } else {
                  parts.push(strings.t("status.connected"))
                }
                return parts.join(" · ")
              }
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          Rectangle {
            id: battPill
            visible: root.connected && root.batteryLevel >= 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            radius: Style.cornerRadius > 0 ? height / 2 : 0
            color: Style.normalFillFor(root.foreground, root.accent)
            border.width: 1
            border.color: root.isLowBattery ? Util.alpha(root.urgent, 0.6) : Util.alpha(root.foreground, 0.14)
            implicitWidth: battRow.implicitWidth + Style.space(14)
            implicitHeight: battRow.implicitHeight + Style.space(8)

            Row {
              id: battRow
              anchors.centerIn: parent
              spacing: Style.space(4)

              Text {
                visible: root.batteryCharging
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "\u{F140B}"
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: Commons.I18n.formatNumber(root.batteryLevel) + "%"
                color: root.isLowBattery ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
            }
          }
        }

        // 1b. Contextual Live Call Strip (0px tall unless a call is ringing/active)
        Rectangle {
          visible: root.activeCall !== null
          width: parent.width
          implicitHeight: callRow.implicitHeight + Style.space(16)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : 0
          color: Util.alpha(root.activeCall && root.activeCall.ringing ? root.urgent : root.accent, 0.16)
          border.width: 1
          border.color: Util.alpha(root.activeCall && root.activeCall.ringing ? root.urgent : root.accent, 0.55)

          Row {
            id: callRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            spacing: Style.space(8)

            OpticalGlyph {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(16)
              height: Style.space(16)
              text: "\u{F03F6}"
              fontFamily: root.fontFamily
              fontSize: Style.font.icon
              color: root.activeCall && root.activeCall.ringing ? root.urgent : root.accent
            }

            Column {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - callBtns.implicitWidth - Style.space(32)
              spacing: Style.space(1)

              Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.activeCall ? Model.sanitizePlain(root.activeCall.name || root.activeCall.number || strings.t("call.unknown"), 36) : ""
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.activeCall && root.activeCall.ringing ? strings.t("call.incoming") : strings.t("call.active")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            Row {
              id: callBtns
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              CursorSurface {
                visible: root.activeCall !== null && root.activeCall.ringing === true && root.activeCall.incoming === true && root.effectiveCallControlAllowed
                implicitWidth: ansLbl.implicitWidth + Style.space(12)
                implicitHeight: Style.space(26)
                bordered: true
                foreground: root.foreground
                accent: root.accent

                Text {
                  id: ansLbl
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: strings.t("call.answer")
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.handleCallAction("answer")
                }
              }

              CursorSurface {
                visible: root.activeCall !== null && root.effectiveCallControlAllowed
                implicitWidth: decLbl.implicitWidth + Style.space(12)
                implicitHeight: Style.space(26)
                bordered: true
                foreground: root.foreground
                accent: root.urgent

                Text {
                  id: decLbl
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.activeCall && root.activeCall.ringing ? strings.t("call.decline") : strings.t("call.end")
                  color: root.urgent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.handleCallAction("decline")
                }
              }
            }
          }
        }

        // 2. Offline / App-Closed Empty State
        Column {
          visible: !root.connected
          width: parent.width
          spacing: Style.space(10)

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: !root.serviceOnline
              ? strings.t("empty.notRunningHint")
              : (root.activeDevice
                ? strings.t("empty.offlineHint").arg(root.deviceDisplayName)
                : strings.t("empty.apiOffHint"))
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          CursorSurface {
            width: parent.width
            implicitHeight: Style.space(34)
            bordered: true
            hasCursor: root.cursorActive && root.focusSection === "primary"
            foreground: root.foreground
            accent: root.accent

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: !root.serviceOnline ? strings.t("action.startApp") : strings.t("action.openSettings")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "primary"; root.selectedIndex = 0 }
              onClicked: {
                if (!root.serviceOnline) root.startNectarLink(true)
                else root.openNectarLinkApp()
              }
            }
          }
        }

        // 3. Connected State: 2x2 Control Center Action Grid
        Grid {
          visible: root.connected
          width: parent.width
          columns: 2
          columnSpacing: Style.space(8)
          rowSpacing: Style.space(8)

          readonly property real tileWidth: Math.floor((width - columnSpacing) / 2)

          // Tile 0: Mirror
          CursorSurface {
            width: parent.tileWidth
            implicitHeight: Style.space(52)
            bordered: true
            current: root.mirrorActive
            hasCursor: root.cursorActive && root.focusSection === "tiles" && root.selectedIndex === 0
            foreground: root.foreground
            accent: root.accent

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(9)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(26)
                height: Style.space(26)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(7)) : 0
                color: root.mirrorActive ? root.accent : Util.alpha(root.foreground, 0.08)

                OpticalGlyph {
                  anchors.centerIn: parent
                  width: Style.space(15)
                  height: Style.space(15)
                  text: root.mirrorAllowed ? "\u{F0989}" : "\u{F011C}"
                  fontFamily: root.fontFamily
                  fontSize: Style.font.icon
                  color: root.mirrorActive ? Commons.Color.background : root.foreground
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.space(36)
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: root.mirrorAllowed ? strings.t("tile.mirror") : strings.t("tile.openPhone")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: !root.mirrorAllowed
                    ? strings.t("tile.openPhoneSub")
                    : (root.mirrorAsking ? strings.t("tile.mirrorAsking")
                      : (root.mirrorActive ? strings.t("tile.mirrorActive") : strings.t("tile.mirrorSub")))
                  color: root.mirrorActive ? root.accent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "tiles"; root.selectedIndex = 0 }
              onClicked: root.toggleMirror()
            }
          }

          // Tile 1: Camera (left: phone webcam, right: take photo)
          CursorSurface {
            width: parent.tileWidth
            implicitHeight: Style.space(52)
            bordered: true
            current: root.webcamActive
            hasCursor: root.cursorActive && root.focusSection === "tiles" && root.selectedIndex === 1
            foreground: root.foreground
            accent: root.accent

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(9)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(26)
                height: Style.space(26)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(7)) : 0
                color: root.webcamActive ? root.accent : Util.alpha(root.foreground, 0.08)

                OpticalGlyph {
                  anchors.centerIn: parent
                  width: Style.space(15)
                  height: Style.space(15)
                  text: "\u{F0567}"
                  fontFamily: root.fontFamily
                  fontSize: Style.font.icon
                  color: root.webcamActive ? Commons.Color.background : root.foreground
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.space(36)
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("tile.camera")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: root.webcamAsking
                    ? strings.t("tile.cameraAsking")
                    : (root.webcamActive ? strings.t("tile.cameraWebcamActive") : strings.t("tile.cameraSub"))
                  color: root.webcamActive ? root.accent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            MouseArea {
              id: cameraMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "tiles"; root.selectedIndex = 1 }
              onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) root.triggerCamera("photo")
                else root.toggleWebcam()
              }
            }

            PanelToolTip {
              visible: cameraMouse.containsMouse
              text: strings.t("tile.cameraTip")
            }
          }

          // Tile 2: Send (left: silent native file picker, right: clipboard)
          CursorSurface {
            width: parent.tileWidth
            implicitHeight: Style.space(52)
            bordered: true
            hasCursor: root.cursorActive && root.focusSection === "tiles" && root.selectedIndex === 2
            foreground: root.foreground
            accent: root.accent

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(9)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(26)
                height: Style.space(26)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(7)) : 0
                color: Util.alpha(root.foreground, 0.08)

                OpticalGlyph {
                  anchors.centerIn: parent
                  width: Style.space(15)
                  height: Style.space(15)
                  text: "\u{F048A}"
                  fontFamily: root.fontFamily
                  fontSize: Style.font.icon
                  color: root.foreground
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.space(36)
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("tile.send")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("tile.sendSub")
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            MouseArea {
              id: sendMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "tiles"; root.selectedIndex = 2 }
              onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) root.sendClipboardNow()
                else root.sendFilesDialog()
              }
            }

            PanelToolTip {
              visible: sendMouse.containsMouse
              text: strings.t("tile.sendTip")
            }
          }

          // Tile 3: Find Phone
          CursorSurface {
            width: parent.tileWidth
            implicitHeight: Style.space(52)
            bordered: true
            current: root.ringingActive
            hasCursor: root.cursorActive && root.focusSection === "tiles" && root.selectedIndex === 3
            foreground: root.foreground
            accent: root.ringingActive ? root.urgent : root.accent

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(9)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(26)
                height: Style.space(26)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(7)) : 0
                color: root.ringingActive ? root.urgent : Util.alpha(root.foreground, 0.08)

                OpticalGlyph {
                  anchors.centerIn: parent
                  width: Style.space(15)
                  height: Style.space(15)
                  text: "\u{F009E}"
                  fontFamily: root.fontFamily
                  fontSize: Style.font.icon
                  color: root.ringingActive ? Commons.Color.background : root.foreground
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.space(36)
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("tile.find")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: root.ringingActive ? strings.t("tile.findActive") : strings.t("tile.findSub")
                  color: root.ringingActive ? root.urgent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "tiles"; root.selectedIndex = 3 }
              onClicked: root.toggleRing()
            }
          }
        }

        // 4. Slim Quick Controls Pill Row (Scan + phone-allowed controls)
        RowLayout {
          visible: root.connected && root.quickControls.length > 0
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: root.quickControls

            CursorSurface {
              required property var modelData
              required property int index

              Layout.fillWidth: true
              Layout.preferredWidth: 1
              implicitHeight: Style.space(30)
              bordered: true
              current: modelData.active === true
              hasCursor: root.cursorActive && root.focusSection === "controls" && root.selectedIndex === index
              foreground: root.foreground
              accent: root.accent

              Row {
                anchors.centerIn: parent
                spacing: Style.space(4)

                OpticalGlyph {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(13)
                  height: Style.space(13)
                  text: modelData.glyph
                  fontFamily: root.fontFamily
                  fontSize: Style.font.iconSmall
                  color: modelData.active ? root.accent : root.foreground
                }

                Text {
                  visible: root.quickControls.length <= 5
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: strings.t(modelData.labelKey)
                  color: modelData.active ? root.accent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: modelData.active === true
                }
              }

              MouseArea {
                id: ctrlMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: { root.cursorActive = true; root.focusSection = "controls"; root.selectedIndex = index }
                onClicked: root.triggerQuickControl(modelData)
              }

              PanelToolTip {
                visible: ctrlMouse.containsMouse
                text: strings.t(modelData.tipKey)
              }
            }
          }
        }

        // 5. Contextual Play-on-Phone Handoff Row
        CursorSurface {
          visible: root.watchAvailable
          width: parent.width
          implicitHeight: Style.space(40)
          bordered: true
          current: root.watchActive
          hasCursor: root.cursorActive && root.focusSection === "handoff"
          foreground: root.foreground
          accent: root.accent

          Row {
            anchors.fill: parent
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            spacing: Style.space(8)

            OpticalGlyph {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(15)
              height: Style.space(15)
              text: root.watchActive ? "\u{F04DB}" : "\u{F040A}"
              fontFamily: root.fontFamily
              fontSize: Style.font.icon
              color: root.watchActive ? root.accent : root.foreground
            }

            Column {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - handoffActionLabel.implicitWidth - Style.space(40)
              spacing: Style.space(1)

              Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: strings.t("handoff.title")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: (root.watchActive ? strings.t("handoff.activeSub") : strings.t("handoff.sub")).arg(root.deviceDisplayName)
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            Text {
              id: handoffActionLabel
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.watchActive ? strings.t("handoff.stop") : strings.t("handoff.action")
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: { root.cursorActive = true; root.focusSection = "handoff"; root.selectedIndex = 0 }
            onClicked: root.triggerPlayOnPhone()
          }
        }

        // 7. Temporary Feedback Toast
        Rectangle {
          visible: root.feedbackText !== ""
          width: parent.width
          implicitHeight: feedbackLabel.implicitHeight + Style.space(10)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
          color: Util.alpha(root.feedbackIsError ? root.urgent : root.accent, 0.14)
          border.width: 1
          border.color: Util.alpha(root.feedbackIsError ? root.urgent : root.accent, 0.42)

          Text {
            id: feedbackLabel
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.feedbackText
            color: root.feedbackIsError ? root.urgent : root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        PanelSeparator {
          visible: root.connected
          width: parent.width
          foreground: root.foreground
        }

        // 8. Quiet Footer
        Item {
          visible: root.connected
          width: parent.width
          implicitHeight: Style.space(24)

          Text {
            anchors.left: parent.left
            anchors.right: openAppBtn.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: strings.t("status.autoSync")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          CursorSurface {
            id: openAppBtn
            anchors.right: parent.right
            anchors.rightMargin: -Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: openAppRow.implicitWidth + Style.space(12)
            implicitHeight: Style.space(24)
            hasCursor: root.cursorActive && root.focusSection === "footer"
            foreground: root.foreground
            accent: root.accent

            Row {
              id: openAppRow
              anchors.centerIn: parent
              spacing: Style.space(4)

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: strings.t("action.openApp")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "\u{F005C}"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "footer"; root.selectedIndex = 0 }
              onClicked: root.openNectarLinkApp()
            }
          }
        }
      }
    }
  }
}
