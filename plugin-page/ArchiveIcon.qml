import QtQuick
import QtQuick.Shapes
import qs.Commons

// An archive box, drawn (2026-12-06, the archive polish): a lid over a box,
// as PaneIcon draws a window, so it is the same on every system and in
// every icon face. `away` (the box that holds the archived): the slot of
// its handle; `back` (restore): an arrow rising out of it. Lines one pixel,
// on whole pixels, in `ink`.
Item {
  id: icon
  required property Item page
  property string mode: "away"          // "away" | "back"
  property color ink: page.dim
  property real size: page.fs(Style.font.bodySmall)
  readonly property int w: Math.round(size * 0.95)
  readonly property int lidH: Math.max(3, Math.round(w * 0.28))
  readonly property int inset: Math.max(1, Math.round(w * 0.09))
  readonly property int bodyH: Math.round(w * 0.86) - lidH + 1
  implicitWidth: w
  implicitHeight: lidH + bodyH - 1
  width: implicitWidth
  height: implicitHeight

  // The lid: on the box when it holds the archived, lifted off when one
  // comes back out of it.
  Rectangle {
    visible: icon.mode === "away"
    x: 0; y: 0
    width: icon.w; height: icon.lidH
    radius: 1
    color: "transparent"
    border.width: 1
    border.color: icon.ink
  }
  // The box under it, a little narrower, sharing the lid's foot.
  Rectangle {
    id: body
    visible: icon.mode === "away"
    x: icon.inset; y: icon.lidH - 1
    width: icon.w - 2 * icon.inset; height: icon.bodyH
    radius: 1
    color: "transparent"
    border.width: 1
    border.color: icon.ink
  }
  // Its handle's slot.
  Rectangle {
    visible: icon.mode === "away"
    width: Math.max(3, Math.round(body.width * 0.4))
    height: 1
    x: Math.round(body.x + (body.width - width) / 2)
    y: Math.round(body.y + Math.max(2, body.height * 0.32))
    color: icon.ink
  }
  // Back out: the open box, and an arrow rising out of it.
  readonly property real trayL: inset - 0.5
  readonly property real trayR: w - inset + 0.5
  readonly property real trayB: height - 0.5
  readonly property real trayT: Math.round(height * 0.45) + 0.5
  readonly property real midX: Math.round(w / 2) - 0.5
  readonly property real arm: Math.max(2, Math.round(w * 0.24))
  Shape {
    visible: icon.mode === "back"
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: icon.ink
      strokeWidth: 1
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      joinStyle: ShapePath.MiterJoin
      startX: icon.trayL; startY: icon.trayT
      PathLine { x: icon.trayL; y: icon.trayB }
      PathLine { x: icon.trayR; y: icon.trayB }
      PathLine { x: icon.trayR; y: icon.trayT }
    }
    ShapePath {
      strokeColor: icon.ink
      strokeWidth: 1
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      startX: icon.midX; startY: icon.height - 3
      PathLine { x: icon.midX; y: 1 }
    }
    ShapePath {
      strokeColor: icon.ink
      strokeWidth: 1
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      startX: icon.midX - icon.arm; startY: 1 + icon.arm
      PathLine { x: icon.midX; y: 0.5 }
      PathLine { x: icon.midX + icon.arm; y: 1 + icon.arm }
    }
  }
}
