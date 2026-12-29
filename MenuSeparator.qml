// Platinum menu divider: an etched grey line with a white highlight.
import QtQuick

Item {
  property var theme
  width: parent ? parent.width : 10
  implicitHeight: 8
  Rectangle { x: 1; width: parent.width - 2; y: 3; height: 1; color: theme.separatorDark }
  Rectangle { x: 1; width: parent.width - 2; y: 4; height: 1; color: theme.separatorLight }
}
