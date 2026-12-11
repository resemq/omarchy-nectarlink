import QtQuick
import QtQuick.Effects
import QtMultimedia
import qs.Commons
import qs.Ui

// Dynamically loaded live viewfinder for NectarLink's virtual webcam (/dev/video*).
// Loaded via Loader in Panel.qml so systems without qt6-multimedia degrade cleanly.
Item {
  id: root

  property bool active: false
  property bool asking: false
  property bool previewMode: false
  property bool torchOn: false
  property bool torchAllowed: false
  property string deviceName: "Phone"
  property real cornerRadius: Style.space(6)
  property color foreground: "#ffffff"
  property color background: "#09081a"
  property color accent: "#8a7fe8"
  property color urgent: "#e86b9a"
  property string fontFamily: Style.font.family

  // Strings supplied from Panel.qml's Translations
  property string waitingTitle: "Waiting for phone…"
  property string waitingHint: "Accept camera prompt on your phone"
  property string unavailableHint: "Streaming to virtual camera"
  property string flipTip: "Flip preview"
  property string lightTip: "Toggle phone light"
  property string hideTip: "Hide preview"
  property string stopTip: "Stop webcam"

  property bool flipped: false

  signal toggleTorchRequested()
  signal collapseRequested()
  signal stopRequested()

  implicitHeight: Math.round(width * 0.54)

  MediaDevices {
    id: mediaDevices
  }

  // Privacy safeguard: only ever bind to NectarLink's own virtual camera,
  // never fall back to the laptop's built-in webcam.
  readonly property var nectarCamera: {
    var cams = mediaDevices.videoInputs
    if (!cams || cams.length === 0) return null
    for (var i = 0; i < cams.length; i++) {
      var desc = String(cams[i].description || "").toLowerCase()
      var camId = String(cams[i].id || "").toLowerCase()
      if (desc.indexOf("nectarlink") !== -1 || camId.indexOf("nectarlink") !== -1) {
        return cams[i]
      }
    }
    return null
  }

  readonly property bool hasRealCamera: !previewMode && nectarCamera !== null
  readonly property bool shouldCapture: active && !asking && hasRealCamera

  CaptureSession {
    id: captureSession
    camera: Camera {
      id: vcam
      cameraDevice: root.nectarCamera ? root.nectarCamera : mediaDevices.defaultVideoInput
      active: root.shouldCapture
    }
    videoOutput: videoOut
  }

  // Rounded clip mask for GPU-accelerated anti-aliased corners
  Rectangle {
    id: roundedMask
    anchors.fill: parent
    radius: root.cornerRadius
    visible: false
    layer.enabled: true
  }

  Item {
    id: stageClip
    anchors.fill: parent
    layer.enabled: true
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: roundedMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

    // Dark matte base behind video
    Rectangle {
      anchors.fill: parent
      color: Qt.darker(root.background, root.background.hslLightness > 0.5 ? 6.0 : 1.4)
    }

    // Live V4L2 video output
    VideoOutput {
      id: videoOut
      anchors.fill: parent
      visible: root.hasRealCamera && !root.asking
      fillMode: VideoOutput.PreserveAspectCrop

      transform: Scale {
        origin.x: videoOut.width / 2
        origin.y: videoOut.height / 2
        xScale: root.flipped ? -1 : 1
      }
    }

    // Clean studio placeholder when in previewMode or virtual device isn't visible yet
    Rectangle {
      anchors.fill: parent
      visible: !root.hasRealCamera || root.asking
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: "#1d242e" }
        GradientStop { position: 1.0; color: "#12161d" }
      }

      Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.asking ? 0 : -Style.space(12)
        spacing: Style.space(6)
        width: parent.width - Style.space(32)

        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Style.space(34)
          height: Style.space(34)
          radius: width / 2
          color: Qt.rgba(1, 1, 1, 0.10)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.22)

          Icon {
            anchors.centerIn: parent
            name: "webcam"
            size: Style.space(16)
            color: "#ffffff"
          }
        }

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: root.asking ? root.waitingTitle : root.unavailableHint
          color: "#f2f4f7"
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        Text {
          visible: root.asking
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: root.waitingHint
          color: Qt.rgba(1, 1, 1, 0.62)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }

    // Whisper-soft bottom gradient scrim (keeps controls readable over bright rooms)
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: parent.height * 0.44
      visible: !root.asking
      opacity: stageHover.containsMouse || root.flipped || root.torchOn ? 0.92 : 0.72
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.06, 0.46) }
      }
    }

    // Hover sensor for smooth glass-pill reveal
    MouseArea {
      id: stageHover
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
    }

    // Centered floating Glass Pill (zero corner badges, clean unified actions)
    Rectangle {
      id: glassPill
      visible: !root.asking
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(8)
      height: Style.space(32)
      width: pillRow.implicitWidth + Style.space(6)
      radius: root.cornerRadius > 0 ? height / 2 : 0
      color: Qt.rgba(0.07, 0.08, 0.10, 0.58)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.22)
      opacity: stageHover.containsMouse || pillHover.containsMouse || root.flipped || root.torchOn ? 1.0 : 0.86
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

      MouseArea {
        id: pillHover
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
      }

      Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: Style.space(2)

        // Flip preview horizontally
        Rectangle {
          id: flipBtn
          width: Style.space(26)
          height: Style.space(26)
          radius: root.cornerRadius > 0 ? width / 2 : 0
          color: root.flipped
            ? Qt.rgba(1, 1, 1, 0.94)
            : (flipMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Icon {
            anchors.centerIn: parent
            name: "flip"
            size: Style.space(13)
            color: root.flipped ? "#121618" : Qt.rgba(1, 1, 1, 0.92)
            strokeWidth: 1.7
          }

          MouseArea {
            id: flipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.flipped = !root.flipped
          }

          PanelToolTip {
            visible: flipMouse.containsMouse
            text: root.flipTip
          }
        }

        // Phone Light (Torch) toggle
        Rectangle {
          id: lightBtn
          visible: root.torchAllowed
          width: Style.space(26)
          height: Style.space(26)
          radius: root.cornerRadius > 0 ? width / 2 : 0
          color: root.torchOn
            ? Qt.rgba(1, 0.94, 0.82, 0.96)
            : (lightMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Icon {
            anchors.centerIn: parent
            name: "light"
            size: Style.space(13)
            color: root.torchOn ? "#8c5200" : Qt.rgba(1, 1, 1, 0.92)
            strokeWidth: 1.75
          }

          MouseArea {
            id: lightMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleTorchRequested()
          }

          PanelToolTip {
            visible: lightMouse.containsMouse
            text: root.lightTip
          }
        }

        // Collapse preview (keeps webcam streaming)
        Rectangle {
          id: hideBtn
          width: Style.space(26)
          height: Style.space(26)
          radius: root.cornerRadius > 0 ? width / 2 : 0
          color: hideMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent"
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Icon {
            anchors.centerIn: parent
            name: "chevronUp"
            size: Style.space(13)
            color: Qt.rgba(1, 1, 1, 0.92)
            strokeWidth: 1.9
          }

          MouseArea {
            id: hideMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.collapseRequested()
          }

          PanelToolTip {
            visible: hideMouse.containsMouse
            text: root.hideTip
          }
        }

        // Subtle hair divider
        Item {
          width: Style.space(5)
          height: Style.space(26)

          Rectangle {
            anchors.centerIn: parent
            width: 1
            height: Style.space(13)
            color: Qt.rgba(1, 1, 1, 0.22)
          }
        }

        // Stop webcam (theme urgent circular button)
        Rectangle {
          id: stopBtn
          width: Style.space(26)
          height: Style.space(26)
          radius: root.cornerRadius > 0 ? width / 2 : 0
          color: stopMouse.containsMouse ? Qt.lighter(root.urgent, 1.08) : root.urgent
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Icon {
            anchors.centerIn: parent
            name: "webcamOff"
            size: Style.space(12)
            color: root.urgent.hslLightness > 0.65 ? "#121618" : "#ffffff"
            strokeWidth: 2.0
          }

          MouseArea {
            id: stopMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stopRequested()
          }

          PanelToolTip {
            visible: stopMouse.containsMouse
            text: root.stopTip
          }
        }
      }
    }
  }

  // Hairline outer frame matching Omarchy theme
  Rectangle {
    anchors.fill: parent
    radius: root.cornerRadius
    color: "transparent"
    border.width: 1
    border.color: Util.alpha(root.foreground, 0.14)
  }
}
