import QtQuick
import QtQuick.Shapes

// Crisp vector icons on a 24x24 grid rendered with Qt Quick's GPU CurveRenderer.
// Follows the active Omarchy theme color live at any DPI scale.
Item {
  id: root

  property string name: "phone"
  property real size: 16
  property color color: "#ffffff"
  property real strokeWidth: 1.85

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  readonly property var paths: ({
    phone: "M 7.5 3 H 16.5 A 2 2 0 0 1 18.5 5 V 19 A 2 2 0 0 1 16.5 21 H 7.5 A 2 2 0 0 1 5.5 19 V 5 A 2 2 0 0 1 7.5 3 Z M 10.5 17.5 H 13.5",
    phoneOff: "M 7.5 3 H 16.5 A 2 2 0 0 1 18.5 5 V 14.5 M 18.5 18.5 V 19 A 2 2 0 0 1 16.5 21 H 7.5 A 2 2 0 0 1 5.5 19 V 8.5 M 3 3 L 21 21",
    bolt: "M 13.5 2.5 L 6 13.5 H 12 L 10.5 21.5 L 18 10.5 H 12 Z",
    mirror: "M 4.5 4.5 H 14.5 A 2 2 0 0 1 16.5 6.5 V 9 M 14.5 15 H 4.5 A 2 2 0 0 1 2.5 13 V 6.5 A 2 2 0 0 1 4.5 4.5 M 16 9 H 20 A 1.5 1.5 0 0 1 21.5 10.5 V 18.5 A 1.5 1.5 0 0 1 20 20 H 16 A 1.5 1.5 0 0 1 14.5 18.5 V 10.5 A 1.5 1.5 0 0 1 16 9 Z",
    webcam: "M 4.5 6.5 H 13.5 A 2 2 0 0 1 15.5 8.5 V 15.5 A 2 2 0 0 1 13.5 17.5 H 4.5 A 2 2 0 0 1 2.5 15.5 V 8.5 A 2 2 0 0 1 4.5 6.5 Z M 15.5 10.2 L 21 7.2 V 16.8 L 15.5 13.8",
    webcamOff: "M 10.5 6.5 H 13.5 A 2 2 0 0 1 15.5 8.5 V 10.5 L 21 7.2 V 16.8 L 17.5 14.9 M 15.5 15.5 A 2 2 0 0 1 13.5 17.5 H 4.5 A 2 2 0 0 1 2.5 15.5 V 8.5 A 2 2 0 0 1 4.5 6.5 H 5.5 M 3 3 L 21 21",
    photo: "M 9.5 5 H 14.5 L 16.5 7.5 H 19 A 2.5 2.5 0 0 1 21.5 10 V 17.5 A 2.5 2.5 0 0 1 19 20 H 5 A 2.5 2.5 0 0 1 2.5 17.5 V 10 A 2.5 2.5 0 0 1 5 7.5 H 7.5 L 9.5 5 Z M 12 10.5 A 3 3 0 1 0 12 16.5 A 3 3 0 1 0 12 10.5 Z",
    scan: "M 4 8.5 V 6 A 2 2 0 0 1 6 4 H 8.5 M 15.5 4 H 18 A 2 2 0 0 1 20 6 V 8.5 M 20 15.5 V 18 A 2 2 0 0 1 18 20 H 15.5 M 8.5 20 H 6 A 2 2 0 0 1 4 18 V 15.5 M 6.5 12 H 17.5",
    send: "M 12 15.5 V 4.5 M 7.5 9 L 12 4.5 L 16.5 9 M 19.5 16 V 18 A 2 2 0 0 1 17.5 20 H 6.5 A 2 2 0 0 1 4.5 18 V 16",
    clipboard: "M 9.5 3 H 14.5 A 1 1 0 0 1 15.5 4 V 5.5 A 1 1 0 0 1 14.5 6.5 H 9.5 A 1 1 0 0 1 8.5 5.5 V 4 A 1 1 0 0 1 9.5 3 Z M 15.5 4.8 H 17 A 2 2 0 0 1 19 6.8 V 18.5 A 2 2 0 0 1 17 20.5 H 7 A 2 2 0 0 1 5 18.5 V 6.8 A 2 2 0 0 1 7 4.8 H 8.5",
    dnd: "M 12.2 3.5 A 6.5 6.5 0 0 0 20.5 11.8 A 8.5 8.5 0 1 1 12.2 3.5 Z",
    ring: "M 6.5 9.5 A 5.5 5.5 0 0 1 17.5 9.5 C 17.5 15 20 16.8 20 16.8 H 4 C 4 16.8 6.5 15 6.5 9.5 Z M 10.3 20 A 1.8 1.8 0 0 0 13.7 20",
    vibrate: "M 8.5 5 H 15.5 A 1.5 1.5 0 0 1 17 6.5 V 17.5 A 1.5 1.5 0 0 1 15.5 19 H 8.5 A 1.5 1.5 0 0 1 7 17.5 V 6.5 A 1.5 1.5 0 0 1 8.5 5 Z M 3.5 8.5 V 15.5 M 20.5 8.5 V 15.5",
    silent: "M 8.5 6 A 5.5 5.5 0 0 1 17.5 9.5 C 17.5 12 18.2 13.8 18.8 15 M 16.2 16.8 H 4 C 4 16.8 6.5 15 6.5 9.5 M 10.3 20 A 1.8 1.8 0 0 0 13.7 20 M 3 3 L 21 21",
    light: "M 12 8.4 A 3.6 3.6 0 1 0 12 15.6 A 3.6 3.6 0 1 0 12 8.4 Z M 12 3.2 V 5.2 M 12 18.8 V 20.8 M 3.2 12 H 5.2 M 18.8 12 H 20.8 M 5.8 5.8 L 7.2 7.2 M 16.8 16.8 L 18.2 18.2 M 18.2 5.8 L 16.8 7.2 M 7.2 16.8 L 5.8 18.2",
    find: "M 12 9.8 A 2.2 2.2 0 1 0 12 14.2 A 2.2 2.2 0 1 0 12 9.8 Z M 16.2 7.8 A 6 6 0 0 1 16.2 16.2 M 7.8 16.2 A 6 6 0 0 1 7.8 7.8 M 19.2 4.8 A 10 10 0 0 1 19.2 19.2 M 4.8 19.2 A 10 10 0 0 1 4.8 4.8",
    refresh: "M 20.5 12 A 8.5 8.5 0 1 1 18 6 M 20.5 3.5 V 9 H 15",
    external: "M 7 17 L 17 7 M 9.5 7 H 17 V 14.5",
    flip: "M 14.5 6.5 L 20 17.5 H 14.5 Z M 12 4.5 V 19.5",
    chevronUp: "M 6.5 14.5 L 12 9 L 17.5 14.5",
    chevronDown: "M 6.5 9.5 L 12 15 L 17.5 9.5",
    chevronRight: "M 9.5 6.5 L 15 12 L 9.5 17.5",
    call: "M 21 16.7 V 19.5 A 2 2 0 0 1 18.8 21.5 A 18.5 18.5 0 0 1 2.5 5.2 A 2 2 0 0 1 4.5 3 H 7.3 A 2 2 0 0 1 9.3 4.7 L 9.9 7.3 A 2 2 0 0 1 9.4 9.2 L 8 10.6 A 14.5 14.5 0 0 0 13.4 16 L 14.8 14.6 A 2 2 0 0 1 16.7 14.1 L 19.3 14.7 A 2 2 0 0 1 21 16.7 Z",
    close: "M 6 6 L 18 18 M 18 6 L 6 18",
    audio: "M 11 5.5 L 6.5 9 H 3 V 15 H 6.5 L 11 18.5 Z M 15.2 8.8 A 4.8 4.8 0 0 1 15.2 15.2 M 18.2 6 A 8.8 8.8 0 0 1 18.2 18",
    play: "M 7.5 5.5 L 19 12 L 7.5 18.5 Z",
    stop: "M 7 7 H 17 V 17 H 7 Z",
    photos: "M 5 4 H 19 A 2 2 0 0 1 21 6 V 18 A 2 2 0 0 1 19 20 H 5 A 2 2 0 0 1 3 18 V 6 A 2 2 0 0 1 5 4 Z M 9 8.5 A 1.3 1.3 0 1 0 9 11.1 A 1.3 1.3 0 1 0 9 8.5 Z M 20.5 15.5 L 15.5 10.5 L 6.5 19.5"
  })

  // Optional filled secondary path (e.g. Apple-style solid left triangle in flip icon)
  readonly property var fillPaths: ({
    flip: "M 9.5 6.5 L 4 17.5 H 9.5 Z"
  })

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    transform: Scale {
      xScale: root.width / 24
      yScale: root.height / 24
    }

    ShapePath {
      strokeWidth: root.strokeWidth
      strokeColor: root.color
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin

      PathSvg {
        path: root.paths[root.name] || root.paths.phone
      }
    }

    ShapePath {
      strokeWidth: 0
      strokeColor: "transparent"
      fillColor: root.fillPaths[root.name] ? root.color : "transparent"

      PathSvg {
        path: root.fillPaths[root.name] || "M 0 0"
      }
    }
  }
}
