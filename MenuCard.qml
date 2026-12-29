// A Platinum pull-down card built from a list of menu items (see menus.js):
// grey card, 1px black outline, hard drop shadow. It hangs below a menu-bar
// title (placement "below") or beside a row as a submenu ("right"). The
// owner handles focus grabbing, submenus and running the chosen item.
import QtQuick
import Quickshell

PopupWindow {
  id: root
  property Item anchorItem: null
  property var theme
  property var items: []
  property bool open: false
  property string placement: "below"
  property bool alignRight: false
  property int heldIndex: -1       // row lit because its submenu is open

  signal picked(var item)
  signal subHovered(var item, Item row, int index)
  signal plainHovered(int index)
  signal dismissed()

  readonly property int shadow: 2

  // The row item for items[i] (a separator's item for a divider).
  function rowAt(i) {
    var kids = column.children
    return (i >= 0 && i < kids.length && kids[i].item) ? kids[i].item : null
  }
  readonly property real contentWidth: {
    var w = 120
    var kids = column.children
    for (var i = 0; i < kids.length; i++)
      if (kids[i].visible && kids[i].implicitWidth) w = Math.max(w, kids[i].implicitWidth)
    return Math.ceil(w)
  }

  visible: open && anchorItem !== null && items.length > 0
  color: "transparent"
  implicitWidth: contentWidth + 2 + shadow
  // Menus taller than the screen scroll, as classic Mac menus did.
  readonly property var anchorScreen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  readonly property real maxListHeight: anchorScreen ? anchorScreen.height - 48 : 800
  readonly property bool scrolls: column.implicitHeight > maxListHeight
  implicitHeight: Math.min(column.implicitHeight, maxListHeight) + 4 + shadow

  anchor {
    item: root.anchorItem
    rect.x: !root.anchorItem ? 0
      : root.placement === "right" ? root.anchorItem.width - 1
      : root.alignRight ? root.anchorItem.width - root.implicitWidth + root.shadow : 0
    rect.y: !root.anchorItem ? 0
      : root.placement === "right" ? -2 : root.anchorItem.height - 1
    adjustment: PopupAdjustment.Slide | PopupAdjustment.FlipX
  }

  Rectangle {
    x: root.shadow; y: root.shadow
    width: root.width - root.shadow; height: root.height - root.shadow
    color: root.theme.shadowColor || Qt.rgba(0, 0, 0, 0.45)
  }
  Rectangle {
    id: card
    width: root.width - root.shadow; height: root.height - root.shadow
    color: root.theme.menuBackground
    border.color: root.theme.menuBorder || root.theme.line
    border.width: 1
    focus: true
    Keys.onEscapePressed: root.dismissed()

    Flickable {
      id: list
      x: 1; y: 2
      width: root.contentWidth
      height: card.height - 4
      contentWidth: width
      contentHeight: column.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: root.scrolls

    Column {
      id: column
      width: root.contentWidth
      Repeater {
        model: root.items
        Loader {
          id: slot
          required property var modelData
          required property int index
          width: column.width
          sourceComponent: modelData.sep ? sepComponent : rowComponent
          Component {
            id: sepComponent
            MenuSeparator { theme: root.theme }
          }
          Component {
            id: rowComponent
            MenuRow {
              id: row
              theme: root.theme
              label: slot.modelData.label || ""
              shortcut: slot.modelData.key || ""
              hasSub: !!(slot.modelData.sub || slot.modelData.provider)
              checked: !!slot.modelData.checked
              enabled: !slot.modelData.disabled
              iconSource: slot.modelData.icon || ""
              held: root.heldIndex === slot.index
              onHovered: hasSub ? root.subHovered(slot.modelData, row, slot.index) : root.plainHovered(slot.index)
              onActivated: root.picked(slot.modelData)
            }
          }
        }
      }
    }
    }

    // Scroll strips: hover to scroll, as on a Mac.
    component ScrollStrip: Rectangle {
      id: strip
      property int direction: 1
      x: 1
      width: card.width - 2
      height: 14
      color: root.theme.menuBackground
      Canvas {
        anchors.centerIn: parent
        width: 9; height: 5
        property color fill: root.theme.text
        onFillChanged: requestPaint()
        onPaint: {
          var c = getContext("2d"); c.reset(); c.fillStyle = fill; c.beginPath()
          if (strip.direction > 0) { c.moveTo(0, 0); c.lineTo(width, 0); c.lineTo(width / 2, height) }
          else { c.moveTo(0, height); c.lineTo(width, height); c.lineTo(width / 2, 0) }
          c.closePath(); c.fill()
        }
      }
      HoverHandler { id: hover }
      Timer {
        interval: 40; repeat: true; running: hover.hovered && strip.visible
        onTriggered: list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, list.contentY + strip.direction * 9))
      }
    }
    ScrollStrip { y: 1; direction: -1; visible: root.scrolls && !list.atYBeginning }
    ScrollStrip { y: card.height - height - 1; direction: 1; visible: root.scrolls && !list.atYEnd }
  }
}
