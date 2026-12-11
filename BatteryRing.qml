import QtQuick
import QtQuick.Shapes
import qs.Commons

// AirBuddy-inspired circular battery arc around the phone icon,
// rendered strictly in the active Omarchy theme's tokens.
Item {
  id: root

  property int level: -1
  property bool connected: false
  property bool charging: false
  property bool lowBattery: false
  property color foreground: "#ffffff"
  property color accent: "#8a7fe8"
  property color urgent: "#e86b9a"
  property real size: Style.space(36)

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  readonly property real clampedLevel: connected && level >= 0 ? Math.max(0, Math.min(100, level)) : 0
  readonly property color ringColor: !connected
    ? Util.alpha(foreground, 0.20)
    : (lowBattery ? urgent : accent)

  property real animatedSweep: clampedLevel * 3.6
  Behavior on animatedSweep {
    NumberAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic }
  }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    // Subtle track circle
    ShapePath {
      strokeWidth: Math.max(2.2, root.size * 0.075)
      strokeColor: Util.alpha(root.foreground, root.connected ? 0.11 : 0.07)
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap

      PathAngleArc {
        centerX: root.width / 2
        centerY: root.height / 2
        radiusX: root.width / 2 - Math.max(2.2, root.size * 0.075)
        radiusY: root.height / 2 - Math.max(2.2, root.size * 0.075)
        startAngle: 0
        sweepAngle: 360
      }
    }

    // Active battery arc starting at 12 o'clock (-90 deg)
    ShapePath {
      strokeWidth: Math.max(2.2, root.size * 0.075)
      strokeColor: root.ringColor
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap

      PathAngleArc {
        centerX: root.width / 2
        centerY: root.height / 2
        radiusX: root.width / 2 - Math.max(2.2, root.size * 0.075)
        radiusY: root.height / 2 - Math.max(2.2, root.size * 0.075)
        startAngle: -90
        sweepAngle: root.animatedSweep
      }
    }
  }

  Icon {
    anchors.centerIn: parent
    name: !root.connected ? "phoneOff" : (root.charging ? "bolt" : "phone")
    size: Math.round(root.size * 0.42)
    color: !root.connected ? Util.alpha(root.foreground, 0.45) : (root.lowBattery ? root.urgent : root.foreground)
    strokeWidth: 1.9
  }
}
