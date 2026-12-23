import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground
  property color badgeColor: Commons.Color.urgent
  property bool warning: false

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  onColorChanged: mark.requestPaint()
  onWidthChanged: mark.requestPaint()
  onHeightChanged: mark.requestPaint()
  onIconSizeChanged: mark.requestPaint()

  Canvas {
    id: mark
    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onPaint: {
      var ctx = getContext("2d")
      var s = Math.min(width, height) / 24
      ctx.reset()
      ctx.clearRect(0, 0, width, height)
      ctx.fillStyle = root.color
      ctx.beginPath()
      ctx.arc(12 * s, 12 * s, 12 * s, 0, Math.PI * 2, false)
      ctx.fill()
      ctx.globalCompositeOperation = "destination-out"
      ctx.beginPath()
      ctx.arc(12 * s, 12 * s, 8 * s, Math.PI, 0, false)
      ctx.closePath()
      ctx.fill()
    }
  }

  BorderSurface {
    visible: root.warning
    width: Math.max(7, parent.width * 0.42)
    height: width
    radius: width / 2
    color: root.badgeColor
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    borderSpec: Border.flat(Commons.Color.popups.background, 1)

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "!"
      color: Commons.Color.background
      font.family: Style.font.family
      font.pixelSize: Math.max(6, parent.height * 0.72)
      font.bold: true
    }
  }
}
