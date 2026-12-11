import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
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
  property string previewDeviceName: "OnePlus 15"
  property int previewBattery: 85
  property bool previewCharging: false
  property int previewFullInMinutes: 0
  property string previewLink: "lan"
  property string previewLiveKind: ""
  property bool previewWatchAllowed: false
  property bool previewIncomingCall: false
  property string previewOtpCode: ""
  property bool previewRecentExpanded: false
  property var previewPhotos: []
  property bool previewDnd: false
  property bool previewTorchOn: false
  property string previewAudioMode: ""

  // --- Settings from shell.json ---
  readonly property bool showBattery: setting("showBattery", true)
  readonly property bool showLivePill: setting("showLivePill", true)
  readonly property bool showOtpPill: setting("showOtpPill", true)
  readonly property bool showWebcamPreview: setting("showWebcamPreview", true)
  readonly property bool hideWhenOffline: setting("hideWhenOffline", false)

  // --- Theme tokens (100% live Omarchy theme, zero hardcoded palette colors) ---
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color background: Commons.Color.background
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Util.alpha(foreground, 0.62)
  readonly property color muted: Util.alpha(foreground, 0.48)
  readonly property color accentInk: {
    var bgDiff = Math.abs(accent.hslLightness - background.hslLightness)
    if (bgDiff >= 0.30) return background
    return accent.hslLightness > 0.56 ? "#101318" : "#f5f7f9"
  }
  readonly property color urgentInk: urgent.hslLightness > 0.62 ? "#101318" : "#ffffff"
  readonly property color surfaceFill: Util.alpha(foreground, 0.052)
  readonly property color surfaceHover: Util.alpha(foreground, 0.095)
  readonly property color accentWash: Util.alpha(accent, 0.14)
  readonly property color urgentWash: Util.alpha(urgent, 0.14)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool vertical: bar ? bar.vertical : false

  // Rounded concentric radii respecting Omarchy theme corners
  readonly property real cardRadius: Style.cornerRadius > 0
    ? Math.max(Style.space(6), Math.min(Style.cornerRadius, Style.space(10)))
    : Style.space(6)
  readonly property real innerRadius: Math.max(Style.space(4), cardRadius - Style.space(2))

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
  property var notificationsList: []
  property var recentPhotosList: []
  property double photosFetchedAt: 0
  property bool photosFetching: false
  property string selectedDeviceId: ""
  property bool requestInFlight: false
  property int actionSeq: 0

  // Webcam preview UI state
  property bool webcamPreviewCollapsed: false
  property bool recentExpanded: false

  // OTP bar copy state
  property string dismissedOtpCode: ""
  property bool barOtpCopiedFlash: false

  // Inline feedback toast inside the popover
  property string feedbackText: ""
  property bool feedbackIsError: false

  // Single unified cursor for mouse + keyboard navigation
  property string focusSection: "bento"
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
          state: { dnd: previewDnd, flashlight: previewTorchOn, ringer: "ring", volume: 49, brightness: 36 }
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
        webcam: previewLiveKind === "webcam" ? "streaming" : (previewLiveKind === "webcamAsking" ? "asking" : "off"),
        phone_audio: (previewLiveKind === "audio" || previewAudioMode === "toPc") ? "playing" : "off",
        pc_audio: (previewLiveKind === "speaker" || previewAudioMode === "toPhone") ? "enabled" : "off",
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

  readonly property var latestOtp: {
    if (previewMode) {
      if (!previewOtpCode) return null
      return {
        code: previewOtpCode,
        formatted: previewOtpCode.length === 6 ? (previewOtpCode.slice(0, 3) + " " + previewOtpCode.slice(3)) : previewOtpCode,
        appName: "Verification",
        timestamp: Math.floor(Date.now() / 1000)
      }
    }
    if (!connected || !privateMessages) return null
    return Model.extractOtpFromNotifications(notificationsList, Math.floor(Date.now() / 1000), 300)
  }

  readonly property var barOtp: {
    if (!showOtpPill || !latestOtp) return null
    if (latestOtp.code === dismissedOtpCode) return null
    var age = Math.floor(Date.now() / 1000) - (latestOtp.timestamp || 0)
    if (!previewMode && latestOtp.timestamp > 0 && age > 90) return null
    return latestOtp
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
  readonly property int deviceVolume: Model.deviceVolumePercent(activeDevice)

  readonly property var liveInfo: Model.liveActivity(connected ? activeDevice : null, connected ? activeSession : null, activeCall)
  readonly property bool showingLivePill: showLivePill && liveInfo.active
  readonly property bool showingOtpPill: !showingLivePill && !barDropZone.containsDrag && (barOtp !== null || barOtpCopiedFlash)
  readonly property var phoneToggles: Model.buildPhoneToggles(activeDevice, effectiveApiLevel)
  readonly property var audioState: Model.audioRoutingState(activeSession, effectiveApiLevel)
  readonly property bool watchActive: activeSession !== null && Model.isPhaseActive(activeSession.watch)
  readonly property bool watchAvailable: connected && activeSession !== null && (watchActive || (activeSession.allowed && activeSession.allowed.watch === true))
  readonly property bool mirrorAllowed: connected && effectiveApiLevel >= 2 && activeSession !== null && (Model.isPhaseActive(activeSession.screen) || (activeSession.allowed && activeSession.allowed.screen === true))
  readonly property bool mirrorActive: connected && activeSession !== null && Model.isPhaseActive(activeSession.screen)
  readonly property bool mirrorAsking: connected && activeSession !== null && activeSession.screen === "asking"
  readonly property bool webcamAllowed: connected && effectiveApiLevel >= 2 && activeSession !== null && (Model.isPhaseActive(activeSession.webcam) || (activeSession.allowed && activeSession.allowed.webcam === true))
  readonly property bool webcamActive: connected && activeSession !== null && Model.isPhaseActive(activeSession.webcam)
  readonly property bool webcamAsking: connected && activeSession !== null && activeSession.webcam === "asking"
  readonly property bool webcamStageVisible: connected && showWebcamPreview && (webcamActive || webcamAsking)
  readonly property bool ringingActive: connected && activeDevice !== null && activeDevice.ringing === true
  readonly property bool torchAllowed: connected && effectiveApiLevel >= 2 && activeDevice && activeDevice.controls && activeDevice.controls.allowed && activeDevice.controls.allowed.flashlight === true
  readonly property bool torchOn: connected && activeDevice && activeDevice.controls && activeDevice.controls.state && activeDevice.controls.state.flashlight === true

  readonly property var effectivePhotos: {
    if (previewMode) return Array.isArray(previewPhotos) ? previewPhotos : []
    return recentPhotosList
  }
  readonly property bool recentSectionVisible: connected && (latestOtp !== null || effectivePhotos.length > 0)

  readonly property string barIconName: {
    if (barDropZone.containsDrag) return "send"
    if (showingLivePill) return liveInfo.icon || "phone"
    if (showingOtpPill) return "clipboard"
    if (!connected) return "phoneOff"
    if (batteryCharging) return "bolt"
    return "phone"
  }

  readonly property string barText: {
    if (barDropZone.containsDrag) return strings.t("bar.drop")
    if (showingLivePill) return liveInfo.customLabel !== "" ? liveInfo.customLabel : strings.t(liveInfo.labelKey)
    if (barOtpCopiedFlash) return strings.t("bar.copied")
    if (barOtp !== null) return barOtp.code
    if (connected && showBattery && batteryLevel >= 0) return Commons.I18n.formatNumber(batteryLevel) + "%"
    return ""
  }

  readonly property string barTooltip: {
    var safeName = Model.neutralizeMarkup(deviceDisplayName, Model.MAX_NAME_LEN)
    if (barDropZone.containsDrag) return strings.t("bar.tooltipDrop").arg(safeName)
    if (barOtp !== null && !showingLivePill) return strings.t("bar.tooltipOtp").arg(barOtp.formatted)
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

  readonly property bool barVisible: !hideWhenOffline || connected || showingLivePill || showingOtpPill || barDropZone.containsDrag || opened

  visible: barVisible
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: visible ? button.implicitHeight : 0

  onWebcamActiveChanged: {
    if (webcamActive) webcamPreviewCollapsed = false
  }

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

  // Calm adaptive refresh: 2s while popover is open or a live session is active, 15s idle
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

  Timer {
    id: otpFlashTimer
    interval: 1600
    repeat: false
    onTriggered: root.barOtpCopiedFlash = false
  }

  onOpenedChanged: {
    if (opened) {
      cursorActive = false
      focusSection = connected ? "bento" : "primary"
      selectedIndex = 0
      recentExpanded = previewMode ? previewRecentExpanded : false
      if (!previewMode) {
        tokenFile.reload()
        refresh()
        if (connected && privateMessages && effectiveApiLevel >= 2) {
          maybeFetchRecentPhotos(false)
        }
      }
    }
  }

  Component.onCompleted: {
    if (previewMode) {
      recentExpanded = previewRecentExpanded
    } else {
      tokenFile.reload()
    }
  }

  function clearConnectionState() {
    appReachable = false
    devicesList = []
    sessionsList = []
    activeCallObj = null
    notificationsList = []
    recentPhotosList = []
    photosFetchedAt = 0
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

  function apiRequest(method, path, bodyObj, onDone, timeoutMs) {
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
    xhr.timeout = timeoutMs > 0 ? timeoutMs : 4500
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
          if (opened || showOtpPill) fetchNotifications(dev.id)
          if (opened) maybeFetchRecentPhotos(false)
        } else {
          activeCallObj = null
          notificationsList = []
        }
      } else {
        sessionsList = []
        activeCallObj = null
        notificationsList = []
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

  function fetchNotifications(deviceId) {
    if (!deviceId) return
    apiRequest("GET", "/v1/notifications?limit=8&device=" + encodeURIComponent(deviceId), null, function(ok, data) {
      if (ok && data && Array.isArray(data.notifications)) {
        notificationsList = data.notifications
      }
    })
  }

  function maybeFetchRecentPhotos(force) {
    if (previewMode || !connected || !activeDevice || !privateMessages || effectiveApiLevel < 2) return
    if (photosFetching) return
    var now = Date.now()
    if (!force && photosFetchedAt > 0 && now - photosFetchedAt < 45000) return
    photosFetching = true
    apiRequest("POST", "/v1/page", { device: activeDevice.id, page: "photos", limit: 4 }, function(ok, data) {
      photosFetching = false
      if (ok && data && Array.isArray(data.items)) {
        recentPhotosList = Model.normalizePhotos(data.items)
        photosFetchedAt = Date.now()
      }
    }, 12000)
  }

  function fetchOriginalPhoto(photo) {
    if (!photo || !photo.id || !connected || !activeDevice) return
    sendPageAction("photo", { id: photo.id }, function() {
      showFeedback(strings.t("feedback.photoFetching").arg(deviceDisplayName), false)
    })
  }

  function copyOtpCode(code, fromBar) {
    if (!code) return
    if (!previewMode) {
      Quickshell.execDetached(["wl-copy", "--", String(code)])
    }
    dismissedOtpCode = String(code)
    if (fromBar) {
      barOtpCopiedFlash = true
      otpFlashTimer.restart()
    } else {
      showFeedback(strings.t("feedback.otpCopied").arg(String(code)), false)
    }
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
    if (turningOn) webcamPreviewCollapsed = false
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

  function stopWebcam() {
    if (!connected || !activeDevice || !webcamActive) return
    toggleWebcam()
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

  function toggleTorchDirect() {
    if (!torchAllowed || !activeDevice) return
    var devId = activeDevice.id
    var nextOn = !torchOn
    patchDeviceLocal(devId, function(d) {
      if (!d.controls) d.controls = {}
      if (!d.controls.state) d.controls.state = {}
      d.controls.state.flashlight = nextOn
    })
    apiRequest("POST", "/v1/phone-toggle", { device: devId, id: "flashlight", on: nextOn }, function(ok) {
      if (ok) {
        settleTimer.interval = 450
        settleTimer.restart()
      } else {
        showFeedback(strings.t("feedback.error"), true)
        refresh()
      }
    })
  }

  function setAudioMode(mode) {
    if (!connected || !activeDevice || !audioState.available) return
    if (mode === audioState.mode) return
    var devId = activeDevice.id
    var cur = audioState.mode
    if (mode === "off") {
      if (cur === "to_pc") {
        patchSessionLocal(devId, function(s) { s.phone_audio = "off" })
        apiRequest("POST", "/v1/session", { device: devId, kind: "phone_audio", on: false }, function(ok) {
          if (!ok) showFeedback(strings.t("feedback.error"), true)
          settleTimer.interval = 450; settleTimer.restart()
        })
      } else if (cur === "to_phone") {
        patchSessionLocal(devId, function(s) { s.pc_audio = "off" })
        apiRequest("POST", "/v1/session", { device: devId, kind: "pc_audio", on: false }, function(ok) {
          if (!ok) showFeedback(strings.t("feedback.error"), true)
          settleTimer.interval = 450; settleTimer.restart()
        })
      }
      return
    }
    var targetKind = mode === "to_pc" ? "phone_audio" : "pc_audio"
    var otherKind = mode === "to_pc" ? "pc_audio" : "phone_audio"
    var stopOther = (mode === "to_pc" && cur === "to_phone") || (mode === "to_phone" && cur === "to_pc")
    patchSessionLocal(devId, function(s) {
      s[otherKind] = "off"
      s[targetKind] = "asking"
    })
    function startTarget() {
      apiRequest("POST", "/v1/session", { device: devId, kind: targetKind, on: true }, function(ok) {
        if (!ok) showFeedback(strings.t("feedback.error"), true)
        settleTimer.interval = 500; settleTimer.restart()
      })
    }
    if (stopOther) {
      apiRequest("POST", "/v1/session", { device: devId, kind: otherKind, on: false }, function() {
        startTarget()
      })
    } else {
      startTarget()
    }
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

  function triggerPhoneToggle(ctrl) {
    if (!ctrl || !connected || !activeDevice) return
    if (ctrl.kind === "find") {
      toggleRing()
      return
    }
    var devId = activeDevice.id
    if (ctrl.kind === "ringer") {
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
      photosFetchedAt = 0
      recentPhotosList = []
      refresh()
    }
  }

  // --- Keyboard cursor model ---
  readonly property var audioModes: {
    var m = [{ id: "off", label: strings.t("ctrl.audioOff") }]
    if (audioState.canToPc) m.push({ id: "to_pc", label: strings.t("ctrl.audioToPc") })
    if (audioState.canToPhone) m.push({ id: "to_phone", label: strings.t("ctrl.audioToPhone") })
    return m
  }

  function sectionOrder() {
    var order = ["bento"]
    if (phoneToggles.length > 0) order.push("toggles")
    if (audioState.available) order.push("audio")
    if (watchAvailable) order.push("handoff")
    if (recentSectionVisible) order.push("recent")
    order.push("footer")
    return order
  }

  function nextSectionAfter(sec) {
    var order = sectionOrder()
    var idx = order.indexOf(sec)
    return idx >= 0 && idx + 1 < order.length ? order[idx + 1] : sec
  }

  function prevSectionBefore(sec) {
    var order = sectionOrder()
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
    // Bento: 0 = Mirror (left tall), 1 = Webcam (right top), 2 = Send (right bottom)
    if (focusSection === "bento") {
      if (dx > 0 && selectedIndex === 0) { selectedIndex = 1; return }
      if (dx < 0 && selectedIndex > 0) { selectedIndex = 0; return }
      if (dy > 0) {
        if (selectedIndex === 1) { selectedIndex = 2; return }
        focusSection = nextSectionAfter("bento")
        selectedIndex = 0
        return
      }
      if (dy < 0 && selectedIndex === 2) { selectedIndex = 1; return }
      return
    }
    if (focusSection === "toggles") {
      if (dx !== 0) {
        selectedIndex = Math.max(0, Math.min(phoneToggles.length - 1, selectedIndex + dx))
        return
      }
      if (dy < 0) {
        focusSection = "bento"
        selectedIndex = selectedIndex > 0 ? 2 : 0
      } else if (dy > 0) {
        focusSection = nextSectionAfter("toggles")
        selectedIndex = 0
      }
      return
    }
    if (focusSection === "audio") {
      if (dx !== 0) {
        selectedIndex = Math.max(0, Math.min(audioModes.length - 1, selectedIndex + dx))
        return
      }
      if (dy < 0) {
        focusSection = prevSectionBefore("audio")
        selectedIndex = 0
      } else if (dy > 0) {
        focusSection = nextSectionAfter("audio")
        selectedIndex = 0
      }
      return
    }
    if (focusSection === "handoff" || focusSection === "recent" || focusSection === "footer") {
      if (dy < 0) {
        var prevSec = prevSectionBefore(focusSection)
        focusSection = prevSec
        selectedIndex = prevSec === "bento" ? 2 : 0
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
    if (focusSection === "bento") {
      if (selectedIndex === 0) toggleMirror()
      else if (selectedIndex === 1) toggleWebcam()
      else if (selectedIndex === 2) sendFilesDialog()
    } else if (focusSection === "toggles") {
      if (selectedIndex >= 0 && selectedIndex < phoneToggles.length) {
        triggerPhoneToggle(phoneToggles[selectedIndex])
      }
    } else if (focusSection === "audio") {
      if (selectedIndex >= 0 && selectedIndex < audioModes.length) {
        setAudioMode(audioModes[selectedIndex].id)
      }
    } else if (focusSection === "handoff") {
      triggerPlayOnPhone()
    } else if (focusSection === "recent") {
      if (effectivePhotos.length > 0) recentExpanded = !recentExpanded
      else if (latestOtp) copyOtpCode(latestOtp.code, false)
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
    function copyOtp(): void {
      if (root.latestOtp) root.copyOtpCode(root.latestOtp.code, false)
    }
    function refresh(): void {
      root.photosFetchedAt = 0
      root.refresh()
    }
  }

  // --- Bar Widget Button ---
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: root.barVisible
    dimmed: !root.connected && !root.showingLivePill && !root.showingOtpPill && !barDropZone.containsDrag
    tooltipText: root.barTooltip
    fixedWidth: root.vertical ? Style.bar.sizeVertical : (barPill.implicitWidth + Style.space(barPill.pillHighlighted ? 8 : 6))
    fixedHeight: root.vertical ? (barPill.implicitHeight + Style.space(6)) : -1

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton && root.barOtp !== null && !root.showingLivePill && !root.opened) {
        root.copyOtpCode(root.barOtp.code, true)
        return
      }
      if (mouseButton === Qt.MiddleButton) {
        if (root.connected) root.toggleWebcam()
        else root.startNectarLink(true)
      } else if (mouseButton === Qt.RightButton) {
        if (root.connected) {
          root.photosFetchedAt = 0
          root.refresh()
        } else {
          root.openNectarLinkApp()
        }
      } else {
        root.toggle()
      }
    }

    // AirDrop-style file drop directly onto the bar icon
    DropArea {
      id: barDropZone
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
      radius: root.innerRadius
      readonly property bool pillHighlighted: root.showingLivePill || root.showingOtpPill || barDropZone.containsDrag
      readonly property color pillTone: root.liveInfo.urgent && root.showingLivePill ? root.urgent : root.accent
      color: pillHighlighted ? Util.alpha(pillTone, 0.16) : "transparent"
      border.width: pillHighlighted ? 1 : 0
      border.color: pillHighlighted ? Util.alpha(pillTone, 0.48) : "transparent"
      implicitWidth: barContent.implicitWidth + (pillHighlighted ? Style.space(12) : Style.space(4))
      implicitHeight: pillHighlighted ? Math.max(barContent.implicitHeight + Style.space(4), Style.space(18)) : barContent.implicitHeight

      Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

      Row {
        id: barContent
        anchors.centerIn: parent
        spacing: Style.space(4)

        readonly property color glyphTint: barDropZone.containsDrag
          ? root.accent
          : (root.showingLivePill
            ? (root.liveInfo.urgent ? root.urgent : root.accent)
            : (root.showingOtpPill
              ? root.accent
              : (root.isLowBattery ? root.urgent : button.foreground)))

        // Live status pulse dot inside highlighted pill
        Rectangle {
          visible: root.showingLivePill && !root.vertical
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(5)
          height: Style.space(5)
          radius: width / 2
          color: barContent.glyphTint
        }

        Icon {
          visible: !root.showingLivePill || root.vertical
          anchors.verticalCenter: parent.verticalCenter
          name: root.barIconName
          size: Math.max(Style.space(13), Style.bar.iconFont)
          color: barContent.glyphTint
          strokeWidth: 1.9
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
    contentWidth: panel.fittedContentWidth(Style.space(376))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(580))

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
        if (ch === "r") {
          root.photosFetchedAt = 0
          root.refresh()
        } else if (ch === "o") {
          root.openNectarLinkApp()
        } else if (root.connected) {
          if (ch === "m") root.toggleMirror()
          else if (ch === "c") root.toggleWebcam()
          else if (ch === "s") root.sendFilesDialog()
          else if (ch === "f") root.toggleRing()
          else if (ch === "y" && root.latestOtp) root.copyOtpCode(root.latestOtp.code, false)
        }
      }

      Controls.ScrollView {
        id: scrollWrap
        anchors.fill: parent
        clip: true
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
        Controls.ScrollBar.vertical.policy: Controls.ScrollBar.AsNeeded

        Column {
          id: mainColumn
          width: scrollWrap.availableWidth
          spacing: Style.space(8)

          // ==========================================================
          // 1. HERO HEADER (Omarchy PanelHero + AirBuddy Battery Ring)
          // ==========================================================
          Item {
            width: parent.width
            implicitHeight: Math.max(heroRing.height, heroLabels.implicitHeight, refreshBtn.height)

            BatteryRing {
              id: heroRing
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              size: Style.space(32)
              level: root.batteryLevel
              connected: root.connected
              charging: root.batteryCharging
              lowBattery: root.isLowBattery
              foreground: root.foreground
              accent: root.accent
              urgent: root.urgent
            }

            Column {
              id: heroLabels
              anchors.left: heroRing.right
              anchors.leftMargin: Style.space(10)
              anchors.right: refreshBtn.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(1)

              Text {
                width: parent.width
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

              Row {
                width: parent.width
                spacing: Style.space(5)

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(5)
                  height: Style.space(5)
                  radius: width / 2
                  color: root.connected
                    ? (root.isLowBattery ? root.urgent : root.accent)
                    : Util.alpha(root.foreground, 0.28)
                }

                Text {
                  width: parent.width - Style.space(10)
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: {
                    if (!root.serviceOnline) {
                      return (root.hasToken ? strings.t("status.notRunning") : strings.t("status.apiOff")).toUpperCase()
                    }
                    if (!root.activeDevice) return strings.t("status.noPairedPhone").toUpperCase()
                    if (!root.connected) return strings.t("status.offline").toUpperCase()
                    var parts = [root.linkLabelText]
                    if (root.batteryLevel >= 0) parts.push(Commons.I18n.formatNumber(root.batteryLevel) + "%")
                    if (root.webcamActive) {
                      parts.push(strings.t("status.camLive"))
                    } else if (root.mirrorActive) {
                      parts.push(strings.t("status.mirrorLive"))
                    } else if (root.batteryCharging) {
                      parts.push(root.fullInMinutes > 0
                        ? strings.t("status.fullInMinutes").arg(Commons.I18n.formatNumber(root.fullInMinutes))
                        : strings.t("status.charging"))
                    } else {
                      parts.push(strings.t("status.connected"))
                    }
                    return parts.join(" · ").toUpperCase()
                  }
                  color: root.isLowBattery ? root.urgent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  font.letterSpacing: 1.0
                }
              }
            }

            // Quiet Refresh button
            Rectangle {
              id: refreshBtn
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(26)
              height: Style.space(26)
              radius: root.innerRadius
              color: refreshMouse.containsMouse ? root.surfaceHover : root.surfaceFill
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }

              Icon {
                anchors.centerIn: parent
                name: "refresh"
                size: Style.space(13)
                color: refreshMouse.containsMouse ? root.foreground : root.dim
                strokeWidth: 1.9
              }

              MouseArea {
                id: refreshMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.photosFetchedAt = 0
                  root.refresh()
                }
              }

              PanelToolTip {
                visible: refreshMouse.containsMouse
                text: strings.t("action.refresh")
              }
            }
          }

          PanelSeparator {
            width: parent.width
            foreground: root.foreground
          }

          // ==========================================================
          // 1b. CONTEXTUAL LIVE CALL STRIP
          // ==========================================================
          Rectangle {
            visible: root.activeCall !== null
            width: parent.width
            implicitHeight: callRow.implicitHeight + Style.space(16)
            radius: root.cardRadius
            color: root.activeCall && root.activeCall.ringing ? root.urgentWash : root.accentWash

            Row {
              id: callRow
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(9)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(28)
                height: Style.space(28)
                radius: width / 2
                color: root.activeCall && root.activeCall.ringing ? root.urgent : root.accent

                Icon {
                  anchors.centerIn: parent
                  name: "call"
                  size: Style.space(13)
                  color: root.activeCall && root.activeCall.ringing ? root.urgentInk : root.accentInk
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - callBtns.implicitWidth - Style.space(46)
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
                  color: root.activeCall && root.activeCall.ringing ? root.urgent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              Row {
                id: callBtns
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(6)

                // Answer circular orb
                Rectangle {
                  visible: root.activeCall !== null && root.activeCall.ringing === true && root.activeCall.incoming === true && root.effectiveCallControlAllowed
                  width: Style.space(28)
                  height: Style.space(28)
                  radius: width / 2
                  color: ansMouse.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent

                  Icon {
                    anchors.centerIn: parent
                    name: "call"
                    size: Style.space(12)
                    color: root.accentInk
                    strokeWidth: 2.0
                  }

                  MouseArea {
                    id: ansMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.handleCallAction("answer")
                  }

                  PanelToolTip {
                    visible: ansMouse.containsMouse
                    text: strings.t("call.answer")
                  }
                }

                // Decline / End circular orb
                Rectangle {
                  visible: root.activeCall !== null && root.effectiveCallControlAllowed
                  width: Style.space(28)
                  height: Style.space(28)
                  radius: width / 2
                  color: decMouse.containsMouse ? Qt.lighter(root.urgent, 1.1) : root.urgent

                  Icon {
                    anchors.centerIn: parent
                    name: "close"
                    size: Style.space(12)
                    color: root.urgentInk
                    strokeWidth: 2.2
                  }

                  MouseArea {
                    id: decMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.handleCallAction("decline")
                  }

                  PanelToolTip {
                    visible: decMouse.containsMouse
                    text: root.activeCall && root.activeCall.ringing ? strings.t("call.decline") : strings.t("call.end")
                  }
                }
              }
            }
          }

          // ==========================================================
          // 2. INLINE LIVE WEBCAM PREVIEW STAGE (when webcam active)
          // ==========================================================
          Item {
            visible: root.webcamStageVisible
            width: parent.width
            implicitHeight: !visible ? 0 : (root.webcamPreviewCollapsed ? reopenBar.implicitHeight : webcamLoader.height)

            // Reopen bar when preview is hidden while camera stays live
            Rectangle {
              id: reopenBar
              visible: root.webcamPreviewCollapsed
              width: parent.width
              implicitHeight: Style.space(32)
              radius: root.cardRadius
              color: root.accentWash

              Row {
                anchors.fill: parent
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(7)

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(6)
                  height: Style.space(6)
                  radius: width / 2
                  color: root.accent
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width - showLbl.implicitWidth - Style.space(24)
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("webcam.showPreview")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Text {
                  id: showLbl
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: strings.t("webcam.show") + " ›"
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.webcamPreviewCollapsed = false
              }
            }

            // Dynamically loaded QtMultimedia preview (degrades gracefully if unavailable)
            Loader {
              id: webcamLoader
              width: parent.width
              visible: !root.webcamPreviewCollapsed
              active: root.webcamStageVisible && !root.webcamPreviewCollapsed
              source: Qt.resolvedUrl("WebcamPreview.qml")
              height: status === Loader.Ready && item
                ? item.implicitHeight
                : (status === Loader.Error ? Style.space(38) : Math.round(width * 0.54))

              onLoaded: {
                if (!item) return
                item.width = Qt.binding(function() { return webcamLoader.width })
                item.active = Qt.binding(function() { return root.opened && root.webcamActive && !root.webcamPreviewCollapsed })
                item.asking = Qt.binding(function() { return root.webcamAsking })
                item.previewMode = Qt.binding(function() { return root.previewMode })
                item.torchOn = Qt.binding(function() { return root.torchOn })
                item.torchAllowed = Qt.binding(function() { return root.torchAllowed })
                item.deviceName = Qt.binding(function() { return root.deviceDisplayName })
                item.cornerRadius = Qt.binding(function() { return root.cardRadius })
                item.foreground = Qt.binding(function() { return root.foreground })
                item.background = Qt.binding(function() { return root.background })
                item.accent = Qt.binding(function() { return root.accent })
                item.urgent = Qt.binding(function() { return root.urgent })
                item.fontFamily = Qt.binding(function() { return root.fontFamily })
                item.waitingTitle = Qt.binding(function() { return strings.t("webcam.waitingTitle").arg(root.deviceDisplayName) })
                item.waitingHint = Qt.binding(function() { return strings.t("webcam.waitingHint") })
                item.unavailableHint = Qt.binding(function() { return strings.t("webcam.unavailableHint") })
                item.flipTip = Qt.binding(function() { return strings.t("webcam.flipTip") })
                item.lightTip = Qt.binding(function() { return strings.t("webcam.lightTip") })
                item.hideTip = Qt.binding(function() { return strings.t("webcam.hideTip") })
                item.stopTip = Qt.binding(function() { return strings.t("webcam.stopTip") })
                item.toggleTorchRequested.connect(root.toggleTorchDirect)
                item.collapseRequested.connect(function() { root.webcamPreviewCollapsed = true })
                item.stopRequested.connect(root.stopWebcam)
              }
            }

            // Graceful fallback when qt6-multimedia is not installed
            Rectangle {
              visible: !root.webcamPreviewCollapsed && webcamLoader.status === Loader.Error
              width: parent.width
              height: Style.space(42)
              radius: root.cardRadius
              color: root.accentWash

              Row {
                anchors.fill: parent
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(8)

                Icon {
                  anchors.verticalCenter: parent.verticalCenter
                  name: "webcam"
                  size: Style.space(14)
                  color: root.accent
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width - fallbackStop.implicitWidth - Style.space(32)
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: strings.t("webcam.unavailableHint")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                Rectangle {
                  id: fallbackStop
                  anchors.verticalCenter: parent.verticalCenter
                  implicitWidth: stopTxt.implicitWidth + Style.space(12)
                  implicitHeight: Style.space(24)
                  radius: root.innerRadius
                  color: root.urgent

                  Text {
                    id: stopTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: strings.t("action.stop")
                    color: root.urgentInk
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stopWebcam()
                  }
                }
              }
            }
          }

          // ==========================================================
          // 3. OFFLINE / APP-CLOSED EMPTY STATE
          // ==========================================================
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

            Rectangle {
              width: parent.width
              height: Style.space(36)
              radius: root.cardRadius
              readonly property bool focused: root.cursorActive && root.focusSection === "primary"
              color: primaryMouse.containsMouse || focused ? root.accent : root.accentWash
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: !root.serviceOnline ? strings.t("action.startApp") : strings.t("action.openSettings")
                color: primaryMouse.containsMouse || parent.focused ? root.accentInk : root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }

              MouseArea {
                id: primaryMouse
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

          // ==========================================================
          // 4. ASYMMETRIC CONTINUITY BENTO (Tonal platters, zero wireframe soup)
          // ==========================================================
          Row {
            visible: root.connected
            width: parent.width
            spacing: Style.space(7)

            readonly property real leftW: Math.floor((width - spacing) * 0.37)
            readonly property real rightW: width - spacing - leftW
            readonly property real rowH: Style.space(42)
            readonly property real bentoH: rowH * 2 + Style.space(6)

            // Bento 0: Left tall Mirror Hero
            Rectangle {
              id: mirrorTile
              width: parent.leftW
              height: parent.bentoH
              radius: root.cardRadius
              readonly property bool focused: root.cursorActive && root.focusSection === "bento" && root.selectedIndex === 0
              color: root.mirrorActive
                ? root.accent
                : (focused ? root.accentWash : (mirrorMouse.containsMouse ? root.surfaceHover : root.surfaceFill))
              border.width: focused && !root.mirrorActive ? 1 : 0
              border.color: Util.alpha(root.accent, 0.45)
              Behavior on color { ColorAnimation { duration: Style.duration(130) } }

              // Top row: icon well + subtle M shortcut badge
              Item {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Style.space(8)
                height: Style.space(24)

                Rectangle {
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(24)
                  height: Style.space(24)
                  radius: root.innerRadius
                  color: root.mirrorActive ? Util.alpha(root.accentInk, 0.16) : root.surfaceHover

                  Icon {
                    anchors.centerIn: parent
                    name: root.mirrorAllowed ? "mirror" : "phone"
                    size: Style.space(13)
                    color: root.mirrorActive ? root.accentInk : root.foreground
                  }
                }

                Rectangle {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(17)
                  height: Style.space(17)
                  radius: Style.space(3)
                  color: "transparent"
                  border.width: 1
                  border.color: root.mirrorActive ? Util.alpha(root.accentInk, 0.35) : Util.alpha(root.foreground, 0.22)

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "M"
                    color: root.mirrorActive ? Util.alpha(root.accentInk, 0.78) : root.muted
                    font.family: root.fontFamily
                    font.pixelSize: Math.max(9, Style.font.caption - 1)
                    font.bold: true
                  }
                }
              }

              // Bottom labels
              Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Style.space(8)
                spacing: Style.space(1)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: root.mirrorAllowed ? strings.t("tile.mirror") : strings.t("tile.openPhone")
                  color: root.mirrorActive ? root.accentInk : root.foreground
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
                  color: root.mirrorActive ? Util.alpha(root.accentInk, 0.82) : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              MouseArea {
                id: mirrorMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: { root.cursorActive = true; root.focusSection = "bento"; root.selectedIndex = 0 }
                onClicked: root.toggleMirror()
              }
            }

            // Right stacked pair: Webcam (+ Photo/Scan) and Send (+ DropArea + Clip)
            Column {
              width: parent.rightW
              spacing: Style.space(6)

              // Bento 1: Webcam + visible ghost Photo & Scan actions
              Rectangle {
                id: webcamTile
                width: parent.width
                height: parent.parent.rowH
                radius: root.cardRadius
                readonly property bool focused: root.cursorActive && root.focusSection === "bento" && root.selectedIndex === 1
                color: root.webcamActive
                  ? root.accentWash
                  : (focused ? root.accentWash : (camMainMouse.containsMouse ? root.surfaceHover : root.surfaceFill))
                border.width: (focused || root.webcamActive) ? 1 : 0
                border.color: Util.alpha(root.accent, root.webcamActive ? 0.36 : 0.45)
                Behavior on color { ColorAnimation { duration: Style.duration(130) } }

                // Main Webcam click area (left portion)
                Item {
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  anchors.right: camMiniActions.left
                  anchors.leftMargin: Style.space(9)
                  anchors.rightMargin: Style.space(4)

                  Row {
                    anchors.fill: parent
                    spacing: Style.space(8)

                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(26)
                      height: Style.space(26)
                      radius: root.innerRadius
                      color: root.webcamActive ? root.accent : root.surfaceHover

                      Icon {
                        anchors.centerIn: parent
                        name: "webcam"
                        size: Style.space(13)
                        color: root.webcamActive ? root.accentInk : root.foreground
                      }
                    }

                    Column {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width - Style.space(34)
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
                        font.bold: root.webcamActive
                      }
                    }
                  }

                  MouseArea {
                    id: camMainMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: { root.cursorActive = true; root.focusSection = "bento"; root.selectedIndex = 1 }
                    onClicked: function(mouse) {
                      if (mouse.button === Qt.RightButton) root.triggerCamera("photo")
                      else root.toggleWebcam()
                    }
                  }

                  PanelToolTip {
                    visible: camMainMouse.containsMouse
                    text: strings.t("tile.cameraTip")
                  }
                }

                // Visible ghost quick buttons: Photo & Scan
                Row {
                  id: camMiniActions
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Rectangle {
                    width: Style.space(24)
                    height: Style.space(24)
                    radius: root.innerRadius
                    color: photoBtnMouse.containsMouse ? root.surfaceHover : "transparent"

                    Icon {
                      anchors.centerIn: parent
                      name: "photo"
                      size: Style.space(13)
                      color: photoBtnMouse.containsMouse ? root.foreground : root.dim
                      strokeWidth: 1.75
                    }

                    MouseArea {
                      id: photoBtnMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.triggerCamera("photo")
                    }

                    PanelToolTip {
                      visible: photoBtnMouse.containsMouse
                      text: strings.t("tile.photoTip")
                    }
                  }

                  Rectangle {
                    width: Style.space(24)
                    height: Style.space(24)
                    radius: root.innerRadius
                    color: scanBtnMouse.containsMouse ? root.surfaceHover : "transparent"

                    Icon {
                      anchors.centerIn: parent
                      name: "scan"
                      size: Style.space(13)
                      color: scanBtnMouse.containsMouse ? root.foreground : root.dim
                      strokeWidth: 1.75
                    }

                    MouseArea {
                      id: scanBtnMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.triggerCamera("scan")
                    }

                    PanelToolTip {
                      visible: scanBtnMouse.containsMouse
                      text: strings.t("tile.scanTip")
                    }
                  }
                }
              }

              // Bento 2: Send + In-Popover AirDrop DropArea + visible Clipboard button
              Rectangle {
                id: sendTile
                width: parent.width
                height: parent.parent.rowH
                radius: root.cardRadius
                readonly property bool focused: root.cursorActive && root.focusSection === "bento" && root.selectedIndex === 2
                readonly property bool dragActive: panelDropZone.containsDrag
                color: dragActive
                  ? root.accentWash
                  : (focused ? root.accentWash : (sendMainMouse.containsMouse ? root.surfaceHover : root.surfaceFill))
                border.width: (dragActive || focused) ? 1 : 0
                border.color: dragActive ? root.accent : Util.alpha(root.accent, 0.45)
                Behavior on color { ColorAnimation { duration: Style.duration(130) } }

                // Subtle dashed drop-target outline at rest (matches AirDrop / Omarchy aesthetic)
                Shape {
                  anchors.fill: parent
                  visible: !sendTile.dragActive && !sendTile.focused
                  preferredRendererType: Shape.CurveRenderer

                  ShapePath {
                    id: sendDashPath
                    strokeWidth: 1
                    strokeColor: Util.alpha(root.foreground, 0.16)
                    fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [4, 4]

                    readonly property real r: Math.min(root.cardRadius, Math.min(sendTile.width, sendTile.height) / 2)
                    readonly property real x0: 0.5
                    readonly property real y0: 0.5
                    readonly property real x1: sendTile.width - 0.5
                    readonly property real y1: sendTile.height - 0.5

                    startX: sendDashPath.x0 + sendDashPath.r
                    startY: sendDashPath.y0
                    PathLine { x: sendDashPath.x1 - sendDashPath.r; y: sendDashPath.y0 }
                    PathArc { x: sendDashPath.x1; y: sendDashPath.y0 + sendDashPath.r; radiusX: sendDashPath.r; radiusY: sendDashPath.r }
                    PathLine { x: sendDashPath.x1; y: sendDashPath.y1 - sendDashPath.r }
                    PathArc { x: sendDashPath.x1 - sendDashPath.r; y: sendDashPath.y1; radiusX: sendDashPath.r; radiusY: sendDashPath.r }
                    PathLine { x: sendDashPath.x0 + sendDashPath.r; y: sendDashPath.y1 }
                    PathArc { x: sendDashPath.x0; y: sendDashPath.y1 - sendDashPath.r; radiusX: sendDashPath.r; radiusY: sendDashPath.r }
                    PathLine { x: sendDashPath.x0; y: sendDashPath.y0 + sendDashPath.r }
                    PathArc { x: sendDashPath.x0 + sendDashPath.r; y: sendDashPath.y0; radiusX: sendDashPath.r; radiusY: sendDashPath.r }
                  }
                }

                DropArea {
                  id: panelDropZone
                  anchors.fill: parent
                  keys: ["text/uri-list"]
                  onDropped: function(drop) {
                    var paths = Model.decodeDropUrls(drop.urls)
                    if (paths.length > 0) root.sendDroppedFiles(paths)
                    drop.accept()
                  }
                }

                Item {
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  anchors.right: clipBtn.left
                  anchors.leftMargin: Style.space(9)
                  anchors.rightMargin: Style.space(4)

                  Row {
                    anchors.fill: parent
                    spacing: Style.space(8)

                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(26)
                      height: Style.space(26)
                      radius: root.innerRadius
                      color: sendTile.dragActive ? root.accent : root.surfaceHover

                      Icon {
                        anchors.centerIn: parent
                        name: "send"
                        size: Style.space(13)
                        color: sendTile.dragActive ? root.accentInk : root.foreground
                      }
                    }

                    Column {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width - Style.space(34)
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
                        text: sendTile.dragActive ? strings.t("tile.sendDropNow") : strings.t("tile.sendSub")
                        color: sendTile.dragActive ? root.accent : root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: sendTile.dragActive
                      }
                    }
                  }

                  MouseArea {
                    id: sendMainMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: { root.cursorActive = true; root.focusSection = "bento"; root.selectedIndex = 2 }
                    onClicked: function(mouse) {
                      if (mouse.button === Qt.RightButton) root.sendClipboardNow()
                      else root.sendFilesDialog()
                    }
                  }

                  PanelToolTip {
                    visible: sendMainMouse.containsMouse
                    text: strings.t("tile.sendTip")
                  }
                }

                // Visible ghost Send Clipboard button
                Rectangle {
                  id: clipBtn
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(24)
                  height: Style.space(24)
                  radius: root.innerRadius
                  color: clipBtnMouse.containsMouse ? root.surfaceHover : "transparent"

                  Icon {
                    anchors.centerIn: parent
                    name: "clipboard"
                    size: Style.space(13)
                    color: clipBtnMouse.containsMouse ? root.foreground : root.dim
                    strokeWidth: 1.75
                  }

                  MouseArea {
                    id: clipBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.sendClipboardNow()
                  }

                  PanelToolTip {
                    visible: clipBtnMouse.containsMouse
                    text: strings.t("tile.clipTip")
                  }
                }
              }
            }
          }

          // ==========================================================
          // 5. PHONE SECTION (Toggles + Live Volume + Two-Way Audio)
          // ==========================================================
          Column {
            visible: root.connected && (root.phoneToggles.length > 0 || root.audioState.available)
            width: parent.width
            spacing: Style.space(6)

            // Section header: PHONE (left) + VOL 49% (right, if reported)
            Item {
              width: parent.width
              implicitHeight: secPhoneTitle.implicitHeight

              Text {
                id: secPhoneTitle
                anchors.left: parent.left
                textFormat: Text.PlainText
                text: strings.t("section.phone").toUpperCase()
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 1.2
              }

              Text {
                visible: root.deviceVolume >= 0
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: strings.t("section.vol").arg(Commons.I18n.formatNumber(root.deviceVolume)).toUpperCase()
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 1.0
              }
            }

            // 4-slot Tonal Toggle Row (DND, Ring, Light, Find)
            RowLayout {
              visible: root.phoneToggles.length > 0
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                model: root.phoneToggles

                Rectangle {
                  id: togChip
                  required property var modelData
                  required property int index

                  Layout.fillWidth: true
                  Layout.preferredWidth: 1
                  implicitHeight: Style.space(38)
                  radius: root.cardRadius
                  readonly property bool focused: root.cursorActive && root.focusSection === "toggles" && root.selectedIndex === index
                  readonly property bool activeOn: modelData.active === true
                  readonly property bool isUrgent: modelData.urgent === true
                  color: isUrgent
                    ? root.urgent
                    : (activeOn
                      ? root.accent
                      : (focused ? root.accentWash : (togMouse.containsMouse ? root.surfaceHover : root.surfaceFill)))
                  border.width: focused && !activeOn ? 1 : 0
                  border.color: Util.alpha(root.accent, 0.45)
                  Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                  Row {
                    anchors.centerIn: parent
                    spacing: Style.space(5)

                    Icon {
                      anchors.verticalCenter: parent.verticalCenter
                      name: modelData.icon
                      size: Style.space(13)
                      color: isUrgent ? root.urgentInk : (activeOn ? root.accentInk : root.foreground)
                      strokeWidth: 1.85
                    }

                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Math.min(implicitWidth, Math.max(Style.space(24), togChip.width - Style.space(28)))
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: strings.t(modelData.labelKey)
                      color: isUrgent ? root.urgentInk : (activeOn ? root.accentInk : root.dim)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                  }

                  MouseArea {
                    id: togMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: { root.cursorActive = true; root.focusSection = "toggles"; root.selectedIndex = index }
                    onClicked: root.triggerPhoneToggle(modelData)
                  }

                  PanelToolTip {
                    visible: togMouse.containsMouse
                    text: strings.t(modelData.tipKey)
                  }
                }
              }
            }

            // Two-Way Audio Segmented Row (Off | To PC | To Phone)
            Item {
              visible: root.audioState.available
              width: parent.width
              implicitHeight: Style.space(26)

              Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(6)

                Icon {
                  anchors.verticalCenter: parent.verticalCenter
                  name: "audio"
                  size: Style.space(13)
                  color: root.audioState.mode !== "off" ? root.accent : root.dim
                  strokeWidth: 1.85
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: strings.t("ctrl.audio")
                  color: root.audioState.mode !== "off" ? root.foreground : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }
              }

              Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Style.space(26)
                width: audioSegRow.implicitWidth + Style.space(4)
                radius: root.cardRadius
                color: root.surfaceFill

                Row {
                  id: audioSegRow
                  anchors.centerIn: parent
                  spacing: Style.space(2)

                  Repeater {
                    model: root.audioModes

                    Rectangle {
                      required property var modelData
                      required property int index

                      readonly property bool selected: root.audioState.mode === modelData.id
                      readonly property bool focused: root.cursorActive && root.focusSection === "audio" && root.selectedIndex === index
                      width: segLbl.implicitWidth + Style.space(14)
                      height: Style.space(22)
                      radius: root.innerRadius
                      color: selected
                        ? root.accent
                        : (focused ? root.accentWash : (segMouse.containsMouse ? root.surfaceHover : "transparent"))
                      Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                      Text {
                        id: segLbl
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: modelData.label
                        color: selected ? root.accentInk : (segMouse.containsMouse ? root.foreground : root.dim)
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }

                      MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: { root.cursorActive = true; root.focusSection = "audio"; root.selectedIndex = index }
                        onClicked: root.setAudioMode(modelData.id)
                      }
                    }
                  }
                }
              }
            }
          }

          // ==========================================================
          // 6. CONTEXTUAL PLAY-ON-PHONE HANDOFF ROW
          // ==========================================================
          Rectangle {
            visible: root.watchAvailable
            width: parent.width
            implicitHeight: Style.space(34)
            radius: root.cardRadius
            readonly property bool focused: root.cursorActive && root.focusSection === "handoff"
            color: root.watchActive
              ? root.accentWash
              : (focused ? root.accentWash : (handoffMouse.containsMouse ? root.surfaceHover : root.surfaceFill))
            border.width: focused ? 1 : 0
            border.color: Util.alpha(root.accent, 0.45)

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(8)

              Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.watchActive ? "stop" : "play"
                size: Style.space(13)
                color: root.watchActive ? root.accent : root.foreground
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - handoffAct.implicitWidth - Style.space(32)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.watchActive ? strings.t("handoff.activeSub").arg(root.deviceDisplayName) : strings.t("handoff.title")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                id: handoffAct
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.watchActive ? strings.t("handoff.stop") : strings.t("handoff.action")
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            MouseArea {
              id: handoffMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.focusSection = "handoff"; root.selectedIndex = 0 }
              onClicked: root.triggerPlayOnPhone()
            }
          }

          // ==========================================================
          // 7. EXPANDABLE RECENT & ALERTS (1-click 2FA + Phone Photos)
          // ==========================================================
          Column {
            visible: root.recentSectionVisible
            width: parent.width
            spacing: Style.space(6)

            Rectangle {
              width: parent.width
              implicitHeight: Style.space(32)
              radius: root.cardRadius
              readonly property bool focused: root.cursorActive && root.focusSection === "recent"
              color: focused ? root.accentWash : (recentMouse.containsMouse ? root.surfaceHover : root.surfaceFill)
              border.width: focused ? 1 : 0
              border.color: Util.alpha(root.accent, 0.45)

              Item {
                anchors.fill: parent
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(8)

                Row {
                  anchors.left: parent.left
                  anchors.right: otpChip.visible ? otpChip.left : recentChevron.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(6)

                  Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "photos"
                    size: Style.space(13)
                    color: root.dim
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Style.space(20)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: {
                      var parts = [strings.t("recent.title")]
                      if (root.latestOtp) parts.push(strings.t("recent.codeLabel").arg(root.latestOtp.formatted))
                      else if (root.effectivePhotos.length > 0) {
                        parts.push(strings.tn("recent.photoCount", root.effectivePhotos.length).arg(Commons.I18n.formatNumber(root.effectivePhotos.length)))
                      }
                      return parts.join(" · ")
                    }
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                }

                // 1-click Copy OTP chip
                Rectangle {
                  id: otpChip
                  visible: root.latestOtp !== null
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  implicitWidth: otpChipLbl.implicitWidth + Style.space(12)
                  implicitHeight: Style.space(22)
                  radius: root.innerRadius
                  color: otpChipMouse.containsMouse ? root.accent : root.accentWash
                  Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                  Text {
                    id: otpChipLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.latestOtp ? root.latestOtp.code : ""
                    color: otpChipMouse.containsMouse ? root.accentInk : root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }

                  MouseArea {
                    id: otpChipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (root.latestOtp) root.copyOtpCode(root.latestOtp.code, false)
                    }
                  }

                  PanelToolTip {
                    visible: otpChipMouse.containsMouse
                    text: root.latestOtp ? strings.t("recent.copyCode").arg(root.latestOtp.formatted) : ""
                  }
                }

                Icon {
                  id: recentChevron
                  visible: !otpChip.visible && root.effectivePhotos.length > 0
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  name: root.recentExpanded ? "chevronUp" : "chevronRight"
                  size: Style.space(12)
                  color: root.dim
                }
              }

              MouseArea {
                id: recentMouse
                anchors.fill: parent
                anchors.rightMargin: otpChip.visible ? (otpChip.implicitWidth + Style.space(12)) : 0
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: { root.cursorActive = true; root.focusSection = "recent"; root.selectedIndex = 0 }
                onClicked: {
                  if (root.effectivePhotos.length > 0) root.recentExpanded = !root.recentExpanded
                  else if (root.latestOtp) root.copyOtpCode(root.latestOtp.code, false)
                }
              }
            }

            // Expandable 4-photo strip
            RowLayout {
              visible: root.recentExpanded && root.effectivePhotos.length > 0
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                model: root.effectivePhotos

                Item {
                  id: photoSlot
                  required property var modelData
                  Layout.fillWidth: true
                  Layout.preferredWidth: 1
                  implicitHeight: width

                  Rectangle {
                    id: thumbMask
                    anchors.fill: parent
                    radius: root.innerRadius
                    visible: false
                    layer.enabled: true
                  }

                  Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: MultiEffect {
                      maskEnabled: true
                      maskSource: thumbMask
                      maskThresholdMin: 0.5
                      maskSpreadAtMin: 1.0
                    }

                    Rectangle {
                      anchors.fill: parent
                      color: root.surfaceFill
                    }

                    Image {
                      anchors.fill: parent
                      source: modelData.thumbnailPath ? ("file://" + modelData.thumbnailPath) : ""
                      fillMode: Image.PreserveAspectCrop
                      asynchronous: true
                      cache: true
                    }

                    Rectangle {
                      anchors.fill: parent
                      color: photoMouse.containsMouse ? Util.alpha(root.accent, 0.24) : "transparent"
                      Behavior on color { ColorAnimation { duration: Style.duration(120) } }
                    }

                    Rectangle {
                      visible: modelData.isVideo === true
                      anchors.right: parent.right
                      anchors.bottom: parent.bottom
                      anchors.margins: Style.space(4)
                      width: Style.space(18)
                      height: Style.space(14)
                      radius: Style.space(3)
                      color: Qt.rgba(0, 0, 0, 0.58)

                      Icon {
                        anchors.centerIn: parent
                        name: "play"
                        size: Style.space(8)
                        color: "#ffffff"
                      }
                    }
                  }

                  Rectangle {
                    anchors.fill: parent
                    radius: root.innerRadius
                    color: "transparent"
                    border.width: 1
                    border.color: photoMouse.containsMouse ? root.accent : Util.alpha(root.foreground, 0.12)
                  }

                  MouseArea {
                    id: photoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.fetchOriginalPhoto(modelData)
                  }

                  PanelToolTip {
                    visible: photoMouse.containsMouse
                    text: strings.t("recent.clickPhotoHint")
                  }
                }
              }
            }
          }

          // ==========================================================
          // 8. TEMPORARY FEEDBACK TOAST
          // ==========================================================
          Rectangle {
            visible: root.feedbackText !== ""
            width: parent.width
            implicitHeight: feedbackLabel.implicitHeight + Style.space(12)
            radius: root.innerRadius
            color: root.feedbackIsError ? root.urgentWash : root.accentWash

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
              font.bold: true
            }
          }

          PanelSeparator {
            visible: root.connected
            width: parent.width
            foreground: root.foreground
          }

          // ==========================================================
          // 9. QUIET OMARCHY FOOTER
          // ==========================================================
          Item {
            visible: root.connected
            width: parent.width
            implicitHeight: Style.space(22)

            Text {
              anchors.left: parent.left
              anchors.right: openAppBtn.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: strings.t("footer.keys")
              color: root.muted
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              id: openAppBtn
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              implicitWidth: openAppRow.implicitWidth + Style.space(12)
              implicitHeight: Style.space(22)
              radius: root.innerRadius
              readonly property bool focused: root.cursorActive && root.focusSection === "footer"
              color: focused ? root.accentWash : (openAppMouse.containsMouse ? root.surfaceHover : root.surfaceFill)
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }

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
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Icon {
                  anchors.verticalCenter: parent.verticalCenter
                  name: "external"
                  size: Style.space(11)
                  color: root.dim
                  strokeWidth: 2.0
                }
              }

              MouseArea {
                id: openAppMouse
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
}
