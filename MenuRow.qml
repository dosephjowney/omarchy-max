// A row inside a Platinum pull-down menu: check mark, optional icon, label,
// and at the right either the keyboard shortcut or a submenu arrow.
import QtQuick

Rectangle {
  id: root
  property alias label: labelText.text
  property string shortcut: ""
  property bool hasSub: false
  property bool checked: false
  property bool enabled: true
  property bool held: false        // lit because its submenu is open
  property string iconSource: ""
  property var theme
  signal activated()
  signal hovered()

  readonly property bool lit: enabled && (mouse.containsMouse || held)
  readonly property color ink: !enabled ? theme.disabledText : lit ? theme.highlightText : theme.text
  readonly property int leftPad: 18 + (iconSource ? 20 : 0)

  width: parent ? parent.width : implicitWidth
  implicitWidth: leftPad + labelText.implicitWidth
               + (shortcut ? 24 + keyText.implicitWidth : 0)
               + (hasSub ? 28 : 0) + 16
  implicitHeight: 18
  color: lit ? theme.highlight : "transparent"

  Text {
    x: 5
    anchors.verticalCenter: parent.verticalCenter
    visible: root.checked
    text: "\u2713"
    textFormat: Text.PlainText
    color: root.ink
    font.family: root.theme.font
    font.pixelSize: root.theme.fontSize
  }
  Image {
    x: 18
    anchors.verticalCenter: parent.verticalCenter
    visible: root.iconSource !== ""
    source: root.iconSource
    width: 16; height: 16
    sourceSize.width: 32; sourceSize.height: 32
    smooth: true
  }
  Text {
    id: labelText
    x: root.leftPad
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    color: root.ink
    font.family: root.theme.font
    font.pixelSize: root.theme.fontSize
    renderType: Text.NativeRendering
  }
  Text {
    id: keyText
    anchors.right: parent.right
    anchors.rightMargin: 10
    anchors.verticalCenter: parent.verticalCenter
    visible: root.shortcut !== "" && !root.hasSub
    text: root.shortcut
    textFormat: Text.PlainText
    color: root.ink
    font.family: root.theme.font
    font.pixelSize: root.theme.fontSize
    renderType: Text.NativeRendering
  }
  // Submenu arrow: a small solid triangle, as Platinum drew it.
  Canvas {
    anchors.right: parent.right
    anchors.rightMargin: 8
    anchors.verticalCenter: parent.verticalCenter
    visible: root.hasSub
    width: 5; height: 9
    property color fill: root.ink
    onFillChanged: requestPaint()
    onPaint: {
      var c = getContext("2d")
      c.reset()
      c.fillStyle = fill
      c.beginPath(); c.moveTo(0, 0); c.lineTo(width, height / 2); c.lineTo(0, height); c.closePath()
      c.fill()
    }
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    onContainsMouseChanged: if (containsMouse) root.hovered()
    onClicked: if (root.enabled && !root.hasSub) root.activated()
  }
}
